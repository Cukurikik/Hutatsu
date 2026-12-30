package com.hutatsu.app.extensions

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.Build
import android.os.IBinder
import com.hutatsu.extension.api.IHutatsuExtensionService
import java.security.MessageDigest

data class DiscoveredSecondaryExtension(
    val packageName: String,
    val extensionId: String,
    val category: String,
    val language: String,
    val apiVersion: Int,
    val nsfw: Boolean,
)

/**
 * Client helper for binding to Hutatsu Secondary Extension APKs (Model B).
 *
 * Mirrors the signing certificate verification enforced server-side in
 * `HutatsuExtensionService.isCallerAllowed()` (AIDL-002).
 */
class SecondaryExtensionClient(
    private val context: Context,
    private val allowedCertSha256: Set<String> = emptySet(),
) {
    private val pm: PackageManager get() = context.packageManager

    fun discoverExtensions(): List<DiscoveredSecondaryExtension> {
        val intent = Intent(ACTION_BIND_SERVICE)
        val services = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentServices(intent, PackageManager.ResolveInfoFlags.of(PackageManager.GET_META_DATA.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentServices(intent, PackageManager.GET_META_DATA)
        }
        return services.mapNotNull { info ->
            val pkg = info.serviceInfo.packageName
            if (!isPackageTrusted(pkg)) return@mapNotNull null
            val meta = info.serviceInfo.applicationInfo?.metaData
            val id = meta?.getString(META_EXTENSION_ID) ?: return@mapNotNull null
            val apiVersion = meta.getInt(META_API_VERSION, -1)
            if (apiVersion < MIN_API_VERSION) return@mapNotNull null
            DiscoveredSecondaryExtension(
                packageName = pkg,
                extensionId = id,
                category = meta.getString(META_CATEGORY).orEmpty(),
                language = meta.getString(META_LANGUAGE).orEmpty(),
                apiVersion = apiVersion,
                nsfw = meta.getBoolean(META_NSFW, false),
            )
        }.distinctBy { it.packageName }
    }

    fun bind(
        targetPackage: String,
        onConnected: (IHutatsuExtensionService) -> Unit,
        onDisconnected: () -> Unit = {},
    ): ServiceConnection? {
        if (!isPackageTrusted(targetPackage)) return null
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
                val aidl = IHutatsuExtensionService.Stub.asInterface(service) ?: return
                onConnected(aidl)
            }

            override fun onServiceDisconnected(name: ComponentName?) {
                onDisconnected()
            }
        }
        val intent = Intent(ACTION_BIND_SERVICE).setPackage(targetPackage)
        return if (context.bindService(intent, connection, Context.BIND_AUTO_CREATE)) {
            connection
        } else {
            null
        }
    }

    fun unbind(connection: ServiceConnection) {
        try {
            context.unbindService(connection)
        } catch (_: IllegalArgumentException) {
        }
    }

    @Suppress("DEPRECATION")
    internal fun isPackageTrusted(targetPackage: String): Boolean {
        if (pm.checkSignatures(context.packageName, targetPackage) == PackageManager.SIGNATURE_MATCH) {
            return true
        }
        if (allowedCertSha256.isEmpty()) return false
        val normalized = allowedCertSha256.map { it.replace(":", "").lowercase() }.toSet()
        return try {
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val info = pm.getPackageInfo(targetPackage, PackageManager.GET_SIGNING_CERTIFICATES)
                val signingInfo = info.signingInfo ?: return false
                if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo.signingCertificateHistory
                }
            } else {
                val info = pm.getPackageInfo(targetPackage, PackageManager.GET_SIGNATURES)
                info.signatures ?: return false
            }
            val digest = MessageDigest.getInstance("SHA-256")
            signatures.any { sig ->
                val hex = digest.digest(sig.toByteArray()).joinToString("") { "%02x".format(it) }
                hex in normalized
            }
        } catch (_: Throwable) {
            false
        }
    }

    companion object {
        const val ACTION_BIND_SERVICE = "com.hutatsu.extension.BIND_SERVICE"
        const val META_API_VERSION = "hutatsu.extension.api_version"
        const val META_EXTENSION_ID = "hutatsu.extension.id"
        const val META_CATEGORY = "hutatsu.extension.category"
        const val META_LANGUAGE = "hutatsu.extension.lang"
        const val META_NSFW = "hutatsu.extension.nsfw"
        const val MIN_API_VERSION = 1
    }
}
