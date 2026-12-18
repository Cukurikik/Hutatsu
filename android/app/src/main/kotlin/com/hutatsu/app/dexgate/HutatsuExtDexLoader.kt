package com.hutatsu.app.dexgate

import android.content.Context
import android.util.Log
import dalvik.system.DexClassLoader
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

/**
 * In-process DEX loader for Hutatsu managed extensions (R2.3).
 *
 * The Dart orchestrator downloads the package APK as-is from R2,
 * verifies size/hash against the signed index, runs the DEX trust
 * gate, swaps the file into place, and writes the pin + native mirror
 * BEFORE calling here. This loader is the enforcement choke point:
 * [DexTrustMirror.verify] recomputes the file hash immediately before
 * the classloader exists, so a file swapped between Dart verification
 * and load is refused. The file is made read-only (Android 14 dynamic
 * code loading requirement) and the optimized-DEX dir is internal.
 *
 * Never throws: every failure is [Result.failure] and the Dart side
 * rolls file + pin back one version. Logs carry ecosystem + reason
 * only — never a site id, package name, path, hash, or class name.
 * After a successful load the extension is full-access code in the
 * app process; the gate is continuity/integrity, not a sandbox.
 */
object HutatsuExtDexLoader {
    private const val TAG = "DexGate"

    /**
     * Loads [apkFile] for [identity] (`hutatsu:<channel>:<siteId>`),
     * optionally resolving [entryClassName] through the new
     * classloader. Returns the loaded class (null when no class name
     * was given) or a failure.
     */
    fun load(
        context: Context,
        identity: String,
        apkFile: File,
        entryClassName: String? = null,
    ): Result<Class<*>?> {
        if (!identity.startsWith("hutatsu:official:") &&
            !identity.startsWith("hutatsu:community:")
        ) {
            Log.w(TAG, "blocked hutatsu badIdentity")
            return Result.failure(
                IllegalArgumentException("not a hutatsu extension identity"),
            )
        }
        if (!apkFile.isFile) {
            Log.w(TAG, "blocked hutatsu unreadable")
            return Result.failure(IllegalStateException("package file missing"))
        }
        // Trust gate first: no classloader exists for an unpinned or
        // hash-mismatched file (mirror logs ecosystem + reason).
        if (!DexTrustMirror.verify(context, identity, apkFile)) {
            return Result.failure(
                IllegalStateException("extension blocked by the trust gate"),
            )
        }
        return try {
            val optimizedDir = File(context.codeCacheDir, "hutatsu_ext_dex")
                .apply { mkdirs() }
            // W^X: Android refuses a still-writable DEX/APK, and
            // Android 14 requires dynamically loaded code files to be
            // read-only. The package was just downloaded into
            // app-private storage, so strip write access first.
            apkFile.setReadOnly()
            val loader = DexClassLoader(
                apkFile.absolutePath,
                optimizedDir.absolutePath,
                null, // librarySearchPath — packages ship no native libs
                context.classLoader,
            )
            val clazz = entryClassName
                ?.takeIf { it.isNotBlank() }
                ?.let { loader.loadClass(it) }
            Result.success(clazz)
        } catch (e: VirtualMachineError) {
            throw e
        } catch (e: Throwable) {
            // ClassNotFound / linkage / static-init failures from
            // extension code are a failed load, not a process crash;
            // Dart rolls back to the previous version.
            Log.w(TAG, "blocked hutatsu nativeLoadFailed")
            Result.failure(e)
        }
    }
}

/**
 * MethodChannel bridge `hutatsu/ext_dex`: `loadDex`
 * {identity, path, className} and `apkTrustInfo` {path} (the Dart
 * gate's manifest/signer facts, read without executing the file).
 * Work runs on the extension IO scope; results return on the main
 * thread. Failure messages carry no path/site/hash.
 */
object HutatsuExtDexBridge {
    fun attach(context: Context, scope: CoroutineScope, channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "loadDex" -> {
                    val identity = call.argument<String>("identity")
                    val path = call.argument<String>("path")
                    val className = call.argument<String>("className")
                    if (identity.isNullOrBlank() || path.isNullOrBlank()) {
                        result.error("bad_args", "identity and path required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch {
                        val loaded = HutatsuExtDexLoader.load(
                            context,
                            identity,
                            File(path),
                            className,
                        )
                        withContext(Dispatchers.Main) {
                            if (loaded.isSuccess) {
                                result.success(
                                    mapOf(
                                        "loaded" to true,
                                        "className" to loaded.getOrNull()?.name,
                                    ),
                                )
                            } else {
                                result.error(
                                    "dex_load_failed",
                                    "Extension could not be loaded.",
                                    null,
                                )
                            }
                        }
                    }
                }
                "apkTrustInfo" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("bad_args", "path required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch {
                        val info = ApkTrust.info(context, path)
                        withContext(Dispatchers.Main) {
                            result.success(info)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
