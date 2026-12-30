package com.hutatsu.app.extensions

import android.content.Context
import android.content.ServiceConnection
import android.os.Handler
import android.os.Looper
import android.os.RemoteException
import com.hutatsu.extension.api.IHutatsuExtensionCallback
import com.hutatsu.extension.api.IHutatsuExtensionService
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Flutter MethodChannel bridge for Hutatsu Secondary Extensions (Model B).
 *
 * Exposes `com.hutatsu.app/secondary_extensions` with:
 * - `discoverExtensions`: returns trusted secondary extension APKs as maps.
 * - `bindAndCall`: binds (or reuses an active binding) and invokes an AIDL method.
 * - `cancelRequest`: forwards cancellation to the target extension service.
 * - `unbind`: unbinds one package (or all active bindings when omitted).
 */
class SecondaryExtensionBridge(
    context: Context,
    allowedCertSha256: Set<String> = emptySet(),
    private val client: SecondaryExtensionClient = SecondaryExtensionClient(context, allowedCertSha256),
) : MethodChannel.MethodCallHandler {

    private data class ActiveBinding(
        val connection: ServiceConnection,
        @Volatile var service: IHutatsuExtensionService? = null,
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val bindings = ConcurrentHashMap<String, ActiveBinding>()

    fun attach(channel: MethodChannel) {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "discoverExtensions" -> handleDiscoverExtensions(result)
            "bindAndCall" -> handleBindAndCall(call, result)
            "cancelRequest" -> handleCancelRequest(call, result)
            "unbind" -> handleUnbind(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleDiscoverExtensions(result: MethodChannel.Result) {
        try {
            val list = client.discoverExtensions().map { ext ->
                mapOf(
                    "packageName" to ext.packageName,
                    "extensionId" to ext.extensionId,
                    "category" to ext.category,
                    "language" to ext.language,
                    "apiVersion" to ext.apiVersion,
                    "nsfw" to ext.nsfw,
                    "compatibilityStatus" to ext.compatibilityStatus.wireName,
                    "incompatibilityReason" to ext.incompatibilityReason,
                    "canBind" to ext.canBind,
                )
            }
            result.success(list)
        } catch (t: Throwable) {
            result.error("discovery_failed", t.message ?: "Failed to discover extensions", null)
        }
    }

    private fun handleBindAndCall(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("packageName")
        val method = call.argument<String>("method")
        val requestJson = call.argument<String>("requestJson").orEmpty()
        val requestId = call.argument<String>("requestId")?.takeIf { it.isNotBlank() }
            ?: UUID.randomUUID().toString()

        if (packageName.isNullOrBlank()) {
            result.error("bad_args", "packageName is required", null)
            return
        }
        if (method.isNullOrBlank()) {
            result.error("bad_args", "method is required", null)
            return
        }

        val completed = AtomicBoolean(false)
        val callback = object : IHutatsuExtensionCallback.Stub() {
            override fun onSuccess(reqId: String?, payloadJson: String?) {
                if (!completed.compareAndSet(false, true)) return
                mainHandler.post {
                    result.success(
                        mapOf(
                            "requestId" to (reqId ?: requestId),
                            "payloadJson" to payloadJson.orEmpty(),
                        ),
                    )
                }
            }

            override fun onError(reqId: String?, errorCode: String?, errorMessage: String?) {
                if (!completed.compareAndSet(false, true)) return
                mainHandler.post {
                    result.error(
                        errorCode?.takeIf { it.isNotBlank() } ?: "extension_error",
                        errorMessage ?: "Extension returned an error",
                        mapOf("requestId" to (reqId ?: requestId)),
                    )
                }
            }
        }

        // Cek ulang versi API dari paket terpasang sebelum bind
        // maupun memakai ulang binding lama: extension bisa saja
        // baru diperbarui ke API yang tidak didukung.
        val verdict = client.checkCompatibility(packageName)
        if (!verdict.canBind) {
            bindings.remove(packageName)?.let { client.unbind(it.connection) }
            result.error(
                "incompatible_api_version",
                verdict.reason ?: "Versi API extension tidak kompatibel",
                mapOf(
                    "compatibilityStatus" to verdict.status.wireName,
                    "apiVersion" to verdict.apiVersion,
                ),
            )
            return
        }

        val existing = bindings[packageName]?.service
        if (existing != null) {
            invokeAidlMethod(existing, method, requestId, requestJson, callback, completed, result)
            return
        }

        var bindingRef: ActiveBinding? = null
        val connection = client.bind(
            targetPackage = packageName,
            onConnected = { service ->
                val active = bindingRef
                if (active != null) {
                    active.service = service
                    bindings[packageName] = active
                }
                invokeAidlMethod(service, method, requestId, requestJson, callback, completed, result)
            },
            onDisconnected = {
                bindings.remove(packageName)
                if (completed.compareAndSet(false, true)) {
                    mainHandler.post {
                        result.error("service_disconnected", "Service disconnected: $packageName", null)
                    }
                }
            },
        )

        if (connection == null) {
            if (completed.compareAndSet(false, true)) {
                result.error("bind_failed", "Failed to bind or untrusted package: $packageName", null)
            }
            return
        }

        bindingRef = ActiveBinding(connection = connection)
        bindings[packageName] = bindingRef
    }

    private fun invokeAidlMethod(
        service: IHutatsuExtensionService,
        method: String,
        requestId: String,
        requestJson: String,
        callback: IHutatsuExtensionCallback,
        completed: AtomicBoolean,
        result: MethodChannel.Result,
    ) {
        try {
            when (method) {
                "getExtensionInfo" -> service.getExtensionInfo(requestId, callback)
                "getCapabilities" -> service.getCapabilities(requestId, callback)
                "getSources" -> service.getSources(requestId, callback)
                "getPopular" -> service.getPopular(requestId, requestJson, callback)
                "search" -> service.search(requestId, requestJson, callback)
                "getDetails" -> service.getDetails(requestId, requestJson, callback)
                "getChapters" -> service.getChapters(requestId, requestJson, callback)
                "getPages" -> service.getPages(requestId, requestJson, callback)
                "getEpisodes" -> service.getEpisodes(requestId, requestJson, callback)
                "getVideoSources" -> service.getVideoSources(requestId, requestJson, callback)
                "getMusicMetadata" -> service.getMusicMetadata(requestId, requestJson, callback)
                "getAudioSources" -> service.getAudioSources(requestId, requestJson, callback)
                "getNovelChapters" -> service.getNovelChapters(requestId, requestJson, callback)
                "getChapterContent" -> service.getChapterContent(requestId, requestJson, callback)
                else -> {
                    if (completed.compareAndSet(false, true)) {
                        mainHandler.post {
                            result.error("unknown_method", "Unsupported AIDL method: $method", null)
                        }
                    }
                }
            }
        } catch (e: RemoteException) {
            if (completed.compareAndSet(false, true)) {
                mainHandler.post {
                    result.error("remote_exception", e.message ?: "RemoteException calling $method", null)
                }
            }
        } catch (t: Throwable) {
            if (completed.compareAndSet(false, true)) {
                mainHandler.post {
                    result.error("invoke_failed", t.message ?: "Failed calling $method", null)
                }
            }
        }
    }

    private fun handleCancelRequest(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("packageName")
        val requestId = call.argument<String>("requestId")
        if (packageName.isNullOrBlank() || requestId.isNullOrBlank()) {
            result.error("bad_args", "packageName and requestId are required", null)
            return
        }
        val service = bindings[packageName]?.service
        if (service == null) {
            result.success(false)
            return
        }
        try {
            service.cancelRequest(requestId)
            result.success(true)
        } catch (e: RemoteException) {
            result.error("remote_exception", e.message ?: "Failed to cancel request", null)
        }
    }

    private fun handleUnbind(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("packageName")
        if (packageName.isNullOrBlank()) {
            val all = bindings.keys.toList()
            for (pkg in all) {
                bindings.remove(pkg)?.let { client.unbind(it.connection) }
            }
            result.success(true)
            return
        }
        val removed = bindings.remove(packageName)
        if (removed != null) {
            client.unbind(removed.connection)
            result.success(true)
        } else {
            result.success(false)
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.hutatsu.app/secondary_extensions"
    }
}
