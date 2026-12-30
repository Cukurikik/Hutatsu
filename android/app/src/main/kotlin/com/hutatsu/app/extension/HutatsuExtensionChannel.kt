package com.hutatsu.app.extension

import android.content.Context
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.util.concurrent.ConcurrentHashMap

/**
 * Flutter MethodChannel bridge (`hutatsu/secondary_ext`) exposing
 * secondary APK discovery and Binder IPC calls to Dart.
 */
object HutatsuExtensionChannel {
    private val clients = ConcurrentHashMap<String, HutatsuExtensionIpcClient>()

    fun attach(context: Context, scope: CoroutineScope, channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "discover" -> {
                    val discovered = HutatsuExtensionDiscovery.discover(context).map { ext ->
                        mapOf(
                            "packageName" to ext.packageName,
                            "serviceClass" to ext.serviceClass,
                            "extensionId" to ext.extensionId,
                            "category" to ext.category,
                            "language" to ext.language,
                            "apiVersion" to ext.apiVersion,
                            "versionName" to ext.versionName,
                            "versionCode" to ext.versionCode,
                            "nsfw" to ext.nsfw,
                            "signerSha256" to ext.signerSha256.toList(),
                            "compatible" to ext.compatible,
                            "compatibilityStatus" to ext.compatibilityStatus.wireName,
                            "incompatibilityReason" to ext.incompatibilityReason,
                            "canBind" to ext.compatible,
                        )
                    }
                    result.success(discovered)
                }

                "invoke" -> {
                    val pkg = call.argument<String>("packageName")
                    val op = call.argument<String>("op")
                    val requestJson = call.argument<String>("requestJson").orEmpty()
                    if (pkg.isNullOrBlank() || op.isNullOrBlank()) {
                        result.error("BAD_ARGS", "packageName and op are required", null)
                        return@setMethodCallHandler
                    }
                    val ext = HutatsuExtensionDiscovery.discover(context)
                        .firstOrNull { it.packageName == pkg }
                    if (ext == null) {
                        result.error("NOT_FOUND", "Extension not found: $pkg", null)
                        return@setMethodCallHandler
                    }
                    // Discovery di atas segar, jadi ini cek ulang
                    // sebelum bind terhadap paket terpasang sekarang.
                    if (!ext.compatible) {
                        result.error(
                            "INCOMPATIBLE_API_VERSION",
                            ext.incompatibilityReason
                                ?: "Versi API extension tidak kompatibel: $pkg",
                            mapOf(
                                "compatibilityStatus" to
                                    ext.compatibilityStatus.wireName,
                                "apiVersion" to ext.apiVersion,
                            ),
                        )
                        return@setMethodCallHandler
                    }
                    val cached = clients[pkg]
                    if (cached != null && cached.extension != ext) {
                        // Paket berubah (update/downgrade) sejak bind
                        // lama: putuskan, jangan pakai binder basi.
                        clients.remove(pkg)?.disconnect()
                    }
                    val client = clients.getOrPut(pkg) { HutatsuExtensionIpcClient(context, ext) }
                    scope.launch {
                        try {
                            val response = client.call { svc, reqId, cb ->
                                when (op) {
                                    "getExtensionInfo" -> svc.getExtensionInfo(reqId, cb)
                                    "getCapabilities" -> svc.getCapabilities(reqId, cb)
                                    "getSources" -> svc.getSources(reqId, cb)
                                    "getPopular" -> svc.getPopular(reqId, requestJson, cb)
                                    "search" -> svc.search(reqId, requestJson, cb)
                                    "getDetails" -> svc.getDetails(reqId, requestJson, cb)
                                    "getChapters" -> svc.getChapters(reqId, requestJson, cb)
                                    "getPages" -> svc.getPages(reqId, requestJson, cb)
                                    "getEpisodes" -> svc.getEpisodes(reqId, requestJson, cb)
                                    "getVideoSources" -> svc.getVideoSources(reqId, requestJson, cb)
                                    "getMusicMetadata" -> svc.getMusicMetadata(reqId, requestJson, cb)
                                    "getAudioSources" -> svc.getAudioSources(reqId, requestJson, cb)
                                    "getNovelChapters" -> svc.getNovelChapters(reqId, requestJson, cb)
                                    "getChapterContent" -> svc.getChapterContent(reqId, requestJson, cb)
                                    else -> error("Unknown IPC op: $op")
                                }
                            }
                            result.success(response)
                        } catch (t: Throwable) {
                            result.error("IPC_ERROR", t.message ?: "IPC call failed", null)
                        }
                    }
                }

                "disconnect" -> {
                    val pkg = call.argument<String>("packageName")
                    if (!pkg.isNullOrBlank()) {
                        clients.remove(pkg)?.disconnect()
                    }
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    fun releaseAll() {
        clients.values.forEach { it.disconnect() }
        clients.clear()
    }
}
