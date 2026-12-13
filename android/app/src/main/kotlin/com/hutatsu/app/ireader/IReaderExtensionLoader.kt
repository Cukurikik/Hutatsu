package com.hutatsu.app.ireader

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import com.hutatsu.app.dexgate.DexTrustMirror
import dalvik.system.DexClassLoader
import ireader.core.source.CatalogSource
import ireader.core.source.Dependencies
import java.io.File

/** A loaded IReader extension: one APK, exactly one source. */
data class IReaderLoadedExtension(
    val pkg: String,
    val versionName: String,
    val versionCode: Long,
    val libVersion: Int,
    val nsfw: Boolean,
    val source: CatalogSource,
)

/**
 * Loads IReader extension APKs via [DexClassLoader] (ronde 54).
 *
 * Type proof, all fail-closed before any classloader exists:
 * package shape `ireader.<slug>.<lang>`, `<uses-feature
 * android:name="ireader.extension">`, meta-data `source.class`
 * exactly `tachiyomix.extension.Extension` (the KSP-generated
 * class, same name in every APK — hence an isolated classloader
 * per extension), libVersion 1..2 from versionName. Then the
 * ronde-52 gate: [DexTrustMirror.verify] with identity
 * `ireader:<pkg>` must pass before [DexClassLoader] is created,
 * so the direct channel path is gated exactly like install/boot.
 * After instantiation, manifest `source.id`/`source.name`/
 * `source.lang` (when declared) must agree with the instance.
 *
 * A nested adapter with no manifest marker cannot be proven or
 * disproven here; the gate is continuity, not a sandbox.
 */
object IReaderExtensionLoader {

    private const val FEATURE = "ireader.extension"
    private const val METADATA_CLASS = "source.class"
    private const val EXPECTED_CLASS = "tachiyomix.extension.Extension"
    private val PKG_PATTERN = Regex("""^ireader\.[a-z0-9_]+\.[a-z]{2,}$""")

    fun libVersionOf(versionName: String): Int? =
        versionName.substringBefore('.').toIntOrNull()

    fun isLibVersionSupported(libVersion: Int): Boolean =
        libVersion in 1..2

    @Suppress("DEPRECATION")
    fun load(context: Context, apkFile: File): Result<IReaderLoadedExtension> =
        runCatching {
            val pm = context.packageManager
            val flags = PackageManager.GET_META_DATA or
                PackageManager.GET_CONFIGURATIONS
            val pkgInfo = pm.getPackageArchiveInfo(apkFile.absolutePath, flags)
                ?: error("Not an APK or could not parse manifest: ${apkFile.name}")

            val appInfo = pkgInfo.applicationInfo
                ?: error("Missing applicationInfo in APK manifest: ${apkFile.name}")
            appInfo.sourceDir = apkFile.absolutePath
            appInfo.publicSourceDir = apkFile.absolutePath
            val pkg = appInfo.packageName
            require(PKG_PATTERN.matches(pkg)) {
                "Not an IReader extension package: $pkg"
            }

            val hasFeature = pkgInfo.reqFeatures?.any { it.name == FEATURE } == true
            require(hasFeature) {
                "Not an IReader extension (missing <uses-feature name=\"$FEATURE\">)"
            }

            val versionName = pkgInfo.versionName
                ?: error("Missing versionName in APK manifest: ${apkFile.name}")
            val versionCode: Long =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    pkgInfo.longVersionCode
                } else {
                    @Suppress("DEPRECATION")
                    pkgInfo.versionCode.toLong()
                }
            val libVersion = libVersionOf(versionName)
                ?: error("Cannot parse lib version from versionName \"$versionName\"")
            require(isLibVersionSupported(libVersion)) {
                "Unsupported IReader libVersion $libVersion (supported: 1..2)"
            }

            val meta = appInfo.metaData
            val declaredClass = meta?.getString(METADATA_CLASS)?.trim()
            require(declaredClass == EXPECTED_CLASS) {
                "Not an IReader extension (source.class must be $EXPECTED_CLASS)"
            }
            // NSFW fail-closed: only an explicit false/0 is clean.
            val nsfw = when (val raw = meta?.get("source.nsfw")) {
                is Boolean -> raw
                is Int -> raw != 0
                is String -> raw.lowercase() !in setOf("false", "0")
                else -> true
            }

            // DEX trust gate (ronde 52): refuse before any classloader
            // exists unless this exact file hash is pinned for
            // ireader:<pkg>. Covers install, boot and direct channel.
            require(DexTrustMirror.verify(context, "ireader:$pkg", apkFile)) {
                "Extension blocked by the trust gate: it is not verified on this device."
            }

            val optimizedDir = File(context.codeCacheDir, "ireader-dex")
                .apply { mkdirs() }
            apkFile.setReadOnly()

            // Isolated per extension: every APK declares the same
            // generated class name, so loaders must never be shared.
            val loader = DexClassLoader(
                apkFile.absolutePath,
                optimizedDir.absolutePath,
                null,
                context.classLoader,
            )
            val clazz = loader.loadClass(EXPECTED_CLASS)
            val deps = Dependencies(
                httpClients = IReaderHttpClients(),
                preferences = IReaderPreferenceStore(context, pkg),
            )
            val instance = clazz
                .getDeclaredConstructor(Dependencies::class.java)
                .newInstance(deps)
            val source = instance as? CatalogSource
                ?: error("IReader extension source is not a CatalogSource")

            // Manifest/instance agreement (id tolerates the leading
            // ':' the upstream build writes into source.id).
            val metaId = when (val raw = meta?.get("source.id")) {
                is Number -> raw.toLong()
                is String -> raw.trim().removePrefix(":").toLongOrNull()
                else -> null
            }
            if (metaId != null) {
                require(metaId == source.id) {
                    "IReader source id mismatch (manifest $metaId, instance ${source.id})"
                }
            }
            val metaName = meta?.getString("source.name")?.trim()
            if (!metaName.isNullOrEmpty()) {
                require(metaName == source.name) {
                    "IReader source name mismatch (manifest $metaName, instance ${source.name})"
                }
            }
            val metaLang = meta?.getString("source.lang")?.trim()
            if (!metaLang.isNullOrEmpty()) {
                require(metaLang == source.lang) {
                    "IReader source lang mismatch (manifest $metaLang, instance ${source.lang})"
                }
            }

            IReaderLoadedExtension(
                pkg = pkg,
                versionName = versionName,
                versionCode = versionCode,
                libVersion = libVersion,
                nsfw = nsfw,
                source = source,
            )
        }
}
