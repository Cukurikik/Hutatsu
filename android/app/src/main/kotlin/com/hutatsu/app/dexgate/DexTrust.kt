package com.hutatsu.app.dexgate

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest

/**
 * Native half of the DEX trust gate (ronde 52).
 *
 * Dart owns decisions, dialogs, and pins; this object is the enforcement
 * choke point inside every classloader path (install, boot, dormant wake,
 * subscription worker, settings fresh-opener). It reads the pin mirror Dart
 * writes to filesDir and refuses to hand a file to a classloader unless
 * its SHA-256 equals the pinned hash for its identity. No pin (legacy
 * extension, quarantined until the user confirms in the sources UI),
 * a corrupt mirror, or an unreadable file all fail closed.
 *
 * Logs carry the ecosystem/reason only — never a package name, file name,
 * hash, or fingerprint.
 */
object DexTrustMirror {
    private const val TAG = "DexGate"
    const val MIRROR_NAME = "dex_trust_pins.json"

    fun mirrorFile(context: Context): File = File(context.filesDir, MIRROR_NAME)

    fun sha256Hex(file: File): String? = try {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        digest.digest().joinToString("") { "%02x".format(it) }
    } catch (_: Exception) {
        null
    }

    /** Pinned hash for [identity], or null when absent/corrupt. */
    fun pinnedHash(context: Context, identity: String): String? = try {
        val mirror = mirrorFile(context)
        if (!mirror.isFile) {
            null
        } else {
            val pins = JSONObject(mirror.readText()).optJSONObject("pins")
            val pin = pins?.optJSONObject(identity)
            pin?.optString("hash")?.takeIf { it.length == 64 }
        }
    } catch (_: Exception) {
        null
    }

    /**
     * True only when [file]'s current hash equals the pin for [identity].
     * Recomputed at load time, so swapping the file between Dart-side
     * verification and classloader creation is detected here.
     */
    fun verify(context: Context, identity: String, file: File): Boolean {
        val expected = pinnedHash(context, identity)
        if (expected == null) {
            Log.w(TAG, "blocked ${identity.substringBefore(':')} legacyUnpinned")
            return false
        }
        val actual = sha256Hex(file)
        if (actual == null || actual != expected) {
            Log.w(TAG, "blocked ${identity.substringBefore(':')} hashMismatchPin")
            return false
        }
        return true
    }

    /** CloudStream identity from a cached file name `name@version@tag.cs3`. */
    fun cloudStreamIdentity(fileName: String): String {
        val base = fileName.removeSuffix(".cs3")
        val parts = base.split("@")
        val name = parts.firstOrNull().orEmpty()
        val tag = if (parts.size > 2) parts.subList(2, parts.size).joinToString("@") else "legacy"
        return "cloudstream:$tag:$name"
    }
}

/**
 * Reads APK trust facts (package, versionCode, signer fingerprints,
 * requested permissions) via PackageManager without executing the file.
 * Used by the Dart gate before install and for the confirmation dialog's
 * permission list.
 */
object ApkTrust {
    @Suppress("DEPRECATION")
    fun info(context: Context, apkPath: String): Map<String, Any?>? {
        val pm = context.packageManager
        // GET_SIGNATURES must ride along on EVERY API level, not only
        // pre-P: getPackageArchiveInfo only checks GET_SIGNATURES when
        // collecting archive certificates, so on Android 13 (and the
        // API 28/29 archive path) GET_SIGNING_CERTIFICATES alone leaves
        // signingInfo null for a correctly signed APK. The signer set
        // then read empty and the Dart gate hard-rejected every repo
        // that declares a signingKey (keiyoushi BookOrbit/Comikey on
        // the owner's phone, 27 Dec 2026) as indexSignerMismatch.
        // Mihon's ExtensionLoader passes both flags the same way.
        val flags = PackageManager.GET_META_DATA or PackageManager.GET_PERMISSIONS or
            PackageManager.GET_SIGNATURES or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                PackageManager.GET_SIGNING_CERTIFICATES
            } else {
                0
            }
        val pkgInfo = try {
            pm.getPackageArchiveInfo(apkPath, flags)
        } catch (_: Exception) {
            null
        } ?: return null

        // Current signers only (R52 review MEDIUM-7): the certificate
        // lineage history is NOT mixed into the signer set, so an index
        // signingKey matches only the signer that actually signed this
        // file, and a rotated signer surfaces as signerChanged for
        // explicit confirmation instead of passing silently via history.
        val certBytes: List<ByteArray> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val signingInfo = pkgInfo.signingInfo
            val current = signingInfo?.apkContentsSigners
                ?.map { it.toByteArray() }
                .orEmpty()
            when {
                current.isNotEmpty() -> current
                // Single-signer APKs on some ROMs return empty
                // apkContentsSigners for archive files; Mihon reads
                // signingCertificateHistory in that branch. Take only
                // the LAST history entry (the active signer), never
                // the whole lineage (R52 review MEDIUM-7).
                signingInfo?.hasMultipleSigners() == false &&
                    !signingInfo.signingCertificateHistory.isNullOrEmpty() ->
                    listOf(signingInfo.signingCertificateHistory.last().toByteArray())
                else -> pkgInfo.signatures?.map { it.toByteArray() }
                    ?: emptyList()
            }
        } else {
            pkgInfo.signatures?.map { it.toByteArray() } ?: emptyList()
        }
        val signers = certBytes.map { bytes ->
            MessageDigest.getInstance("SHA-256").digest(bytes)
                .joinToString("") { "%02x".format(it) }
        }.distinct().sorted()

        val versionCode: Long = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkgInfo.longVersionCode
        } else {
            pkgInfo.versionCode.toLong()
        }
        return mapOf(
            "packageName" to (pkgInfo.packageName ?: ""),
            "versionCode" to versionCode,
            "signers" to signers,
            "permissions" to (pkgInfo.requestedPermissions?.toList() ?: emptyList()),
        )
    }
}
