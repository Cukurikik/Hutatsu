package com.hutatsu.app.extension

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import com.hutatsu.extension.api.IHutatsuExtensionCallback
import com.hutatsu.extension.api.IHutatsuExtensionService
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.withTimeout
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Bound-Service Binder IPC client for a single secondary Hutatsu extension APK.
 *
 * Uses explicit component intents, timeout enforcement, per-request cancellation,
 * and IBinder.DeathRecipient for process-death recovery.
 */
class HutatsuExtensionIpcClient(
    private val context: Context,
    val extension: DiscoveredExtension,
) {
    private var service: IHutatsuExtensionService? = null
    private var bound = false
    private val pending = ConcurrentHashMap<String, CompletableDeferred<String>>()

    private val deathRecipient = IBinder.DeathRecipient {
        failAllPending("EXTENSION_DIED", "Extension process terminated unexpectedly")
        service = null
        bound = false
    }

    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            if (binder == null) return
            try {
                binder.linkToDeath(deathRecipient, 0)
            } catch (_: Exception) {
            }
            service = IHutatsuExtensionService.Stub.asInterface(binder)
            connectDeferred?.complete(Unit)
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            failAllPending("DISCONNECTED", "Extension service disconnected")
            service = null
            bound = false
        }
    }

    private var connectDeferred: CompletableDeferred<Unit>? = null

    suspend fun ensureConnected(timeoutMs: Long = 10_000L): IHutatsuExtensionService {
        // Gerbang terakhir sebelum bind: status discovery yang
        // dibawa client ini harus compatible.
        val verdict = HutatsuExtensionApi.evaluate(extension.apiVersion)
        if (!verdict.canBind || !extension.compatible) {
            throw IllegalStateException(
                verdict.reason ?: extension.incompatibilityReason
                    ?: "Versi API extension tidak kompatibel",
            )
        }
        service?.let { return it }
        val deferred = CompletableDeferred<Unit>()
        connectDeferred = deferred
        val intent = Intent(HutatsuExtensionDiscovery.ACTION_BIND_SERVICE).apply {
            component = ComponentName(extension.packageName, extension.serviceClass)
        }
        val ok = context.bindService(intent, connection, Context.BIND_AUTO_CREATE)
        if (!ok) {
            throw IllegalStateException("Failed to bind to ${extension.packageName}")
        }
        bound = true
        withTimeout(timeoutMs) { deferred.await() }
        return service ?: error("Service binder was null after connect")
    }

    suspend fun call(
        timeoutMs: Long = 15_000L,
        invoke: (IHutatsuExtensionService, String, IHutatsuExtensionCallback) -> Unit,
    ): String {
        val svc = ensureConnected()
        val requestId = UUID.randomUUID().toString()
        val deferred = CompletableDeferred<String>()
        pending[requestId] = deferred

        val callback = object : IHutatsuExtensionCallback.Stub() {
            override fun onSuccess(id: String, payloadJson: String) {
                pending.remove(id)?.complete(payloadJson)
            }

            override fun onError(id: String, errorCode: String, errorMessage: String) {
                pending.remove(id)?.completeExceptionally(
                    IllegalStateException("$errorCode: $errorMessage"),
                )
            }
        }

        return try {
            invoke(svc, requestId, callback)
            withTimeout(timeoutMs) { deferred.await() }
        } catch (e: TimeoutCancellationException) {
            pending.remove(requestId)
            try {
                svc.cancelRequest(requestId)
            } catch (_: Exception) {
            }
            throw e
        }
    }

    fun disconnect() {
        failAllPending("CLOSED", "IPC client closed")
        service?.asBinder()?.let {
            try {
                it.unlinkToDeath(deathRecipient, 0)
            } catch (_: Exception) {
            }
        }
        if (bound) {
            try {
                context.unbindService(connection)
            } catch (_: Exception) {
            }
        }
        service = null
        bound = false
    }

    private fun failAllPending(code: String, message: String) {
        val ex = IllegalStateException("$code: $message")
        pending.values.forEach { it.completeExceptionally(ex) }
        pending.clear()
    }
}
