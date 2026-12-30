package com.hutatsu.app.extension

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import java.security.MessageDigest

/**
 * Discovers independently installed Hutatsu secondary extension APKs via
 * Android package visibility (<queries> intent filter for BIND_SERVICE).
 *
 * Does NOT use unrestricted package enumeration or DexClassLoader.
 */
data class DiscoveredExtension(
    val packageName: String,
    val serviceClass: String,
    val extensionId: String,
    val category: String,
    val language: String,
    val apiVersion: Int,
    val versionName: String,
    val versionCode: Long,
    val nsfw: Boolean,
    val signerSha256: Set<String>,
    val compatible: Boolean,
    val incompatibilityReason: String? = null,
)

object HutatsuExtensionDiscovery {
    const val ACTION_BIND_SERVICE = "com.hutatsu.extension.BIND_SERVICE"
    const val MIN_SUPPORTED_API_VERSION = 1
    const val MAX_SUPPORTED_API_VERSION = 1

    private const val META_API_VERSION = "hutatsu.extension.api_version"
    private const val META_EXTENSION_ID = "hutatsu.extension.id"
    private const val META_CATEGORY = "hutatsu.extension.category"
    private const val META_LANGUAGE = "hutatsu.extension.lang"
    private const val META_NSFW = "hutatsu.extension.nsfw"

    @Suppress("DEPRECATION")
    fun discover(context: Context): List<DiscoveredExtension> {
        val pm = context.packageManager
        val intent = Intent(ACTION_BIND_SERVICE)
        val services = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentServices(intent, PackageManager.ResolveInfoFlags.of(PackageManager.GET_META_DATA.toLong()))
        } else {
            pm.queryIntentServices(intent, PackageManager.GET_META_DATA)
        }

        val seenIds = mutableSetOf<String>()
        val results = mutableListOf<DiscoveredExtension>()

        for (resolve in services) {
            val svc = resolve.serviceInfo ?: continue
            val pkg = svc.packageName
            val sigFlags = PackageManager.GET_META_DATA or
                PackageManager.GET_SIGNATURES or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    PackageManager.GET_SIGNING_CERTIFICATES
                } else {
                    0
                }
            val pkgInfo = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(sigFlags.toLong()))
                } else {
                    pm.getPackageInfo(pkg, sigFlags)
                }
            } catch (_: Exception) {
                continue
            }

            val meta = pkgInfo.applicationInfo?.metaData
            val apiVersion = meta?.getInt(META_API_VERSION, 0) ?: 0
            val extId = meta?.getString(META_EXTENSION_ID).orEmpty().ifBlank { pkg }
            val category = meta?.getString(META_CATEGORY).orEmpty().uppercase()
            val language = meta?.getString(META_LANGUAGE).orEmpty().ifBlank { "all" }
            val nsfw = meta?.getBoolean(META_NSFW, false) ?: false
            val versionName = pkgInfo.versionName.orEmpty()
            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pkgInfo.longVersionCode
            } else {
                pkgInfo.versionCode.toLong()
            }
            val signers = extractSignerSha256(pkgInfo)

            val reason = when {
                apiVersion !in MIN_SUPPORTED_API_VERSION..MAX_SUPPORTED_API_VERSION ->
                    "Unsupported API version: $apiVersion"
                !seenIds.add(extId) ->
                    "Duplicate extension identity: $extId"
                signers.isEmpty() ->
                    "Missing signing certificate"
                else -> null
            }

            results.add(
                DiscoveredExtension(
                    packageName = pkg,
                    serviceClass = svc.name,
                    extensionId = extId,
                    category = category,
                    language = language,
                    apiVersion = apiVersion,
                    versionName = versionName,
                    versionCode = versionCode,
                    nsfw = nsfw,
                    signerSha256 = signers,
                    compatible = reason == null,
                    incompatibilityReason = reason,
                ),
            )
        }
        return results
    }

    @Suppress("DEPRECATION")
    private fun extractSignerSha256(pkgInfo: android.content.pm.PackageInfo): Set<String> {
        val raw = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = pkgInfo.signingInfo
            if (info?.hasMultipleSigners() == true) {
                info.apkContentsSigners
            } else {
                info?.signingCertificateHistory ?: pkgInfo.signatures
            }
        } else {
            pkgInfo.signatures
        } ?: return emptySet()

        return raw.mapNotNull { sig ->
            try {
                MessageDigest.getInstance("SHA-256")
                    .digest(sig.toByteArray())
                    .joinToString("") { "%02x".format(it) }
            } catch (_: Exception) {
                null
            }
        }.toSet()
    }
}
