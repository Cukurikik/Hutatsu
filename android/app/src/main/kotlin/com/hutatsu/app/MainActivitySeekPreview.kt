package com.hutatsu.app

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.util.Log
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.BackoffPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import com.hutatsu.app.cloudstream.SubscriptionWorker
import java.util.concurrent.TimeUnit
import java.io.ByteArrayOutputStream

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

internal fun MainActivity.ensureRetriever(
    url: String,
    headers: Map<String, String>?,
): MediaMetadataRetriever? {
    if (retriever != null && currentUrl == url) return retriever
    releaseRetriever()
    val r = MediaMetadataRetriever()
    try {
        Log.d(MainActivity.TAG, "setDataSource url=$url headers=${headers?.keys}")
        when {
            url.startsWith("http") -> r.setDataSource(url, headers ?: emptyMap())
            url.startsWith("content://") -> r.setDataSource(this, Uri.parse(url))
            url.startsWith("file://") -> r.setDataSource(url.removePrefix("file://"))
            else -> r.setDataSource(url)
        }
        Log.d(MainActivity.TAG, "setDataSource OK")
    } catch (e: Exception) {
        Log.w(MainActivity.TAG, "setDataSource FAILED: ${e.message}")
        try { r.release() } catch (_: Exception) {}
        return null
    }
    retriever = r
    currentUrl = url
    return r
}

internal fun MainActivity.extractFrame(
    url: String,
    positionMs: Long,
    headers: Map<String, String>?,
    maxWidth: Int,
): ByteArray? {
    return try {
        val r = ensureRetriever(url, headers) ?: return null
        val timeUs = positionMs * 1000L
        val bmp: Bitmap = (
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                    r.getScaledFrameAtTime(
                        timeUs,
                        MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                        maxWidth,
                        maxWidth,
                    )
                } else {
                    r.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                        ?.let { scaleDown(it, maxWidth) }
                }
                ) ?: run {
            Log.w(MainActivity.TAG, "frame NULL (decoder returned no bitmap) pos=${positionMs}ms")
            return null
        }
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 70, out)
        bmp.recycle()
        val bytes = out.toByteArray()
        Log.d(MainActivity.TAG, "frame OK pos=${positionMs}ms bytes=${bytes.size}")
        bytes
    } catch (e: Exception) {
        Log.w(MainActivity.TAG, "frame FAILED pos=${positionMs}ms: ${e.message}")
        null
    }
}

internal fun MainActivity.scaleDown(src: Bitmap, maxWidth: Int): Bitmap {
    if (src.width <= maxWidth) return src
    val ratio = src.height.toFloat() / src.width.toFloat()
    val h = (maxWidth * ratio).toInt().coerceAtLeast(1)
    val scaled = Bitmap.createScaledBitmap(src, maxWidth, h, true)
    if (scaled != src) src.recycle()
    return scaled
}

internal fun MainActivity.releaseRetriever() {
    try { retriever?.release() } catch (_: Exception) {}
    retriever = null
    currentUrl = null
}

/** Merge the CS subscriptions mirrored from Dart into the native store,
 *  PRESERVING the background worker's advanced episode counts (only brand-new
 *  subs take the incoming baseline), then (re)schedule the periodic worker. */
internal fun MainActivity.mergeSubscriptions(incoming: List<Map<String, Any?>>) {
    val prefs = getSharedPreferences("hutatsu_cs", android.content.Context.MODE_PRIVATE)
    val existing = runCatching {
        org.json.JSONArray(prefs.getString("subscriptions", "[]"))
    }.getOrDefault(org.json.JSONArray())
    val counts = HashMap<String, Int>()
    for (i in 0 until existing.length()) {
        val o = existing.getJSONObject(i)
        counts["${o.optString("apiName")}|${o.optString("url")}"] = o.optInt("lastCount", 0)
    }
    val merged = org.json.JSONArray()
    for (m in incoming) {
        val apiName = m["apiName"]?.toString() ?: continue
        val url = m["url"]?.toString() ?: continue
        if (apiName.isEmpty() || url.isEmpty()) continue
        // Never let the baseline go backwards, but a Dart-side advance
        // (its sweep already alerted) must raise the native baseline
        // too, or the worker alerts the same episode again.
        val incoming = (m["lastCount"] as? Number)?.toInt() ?: 0
        val last = maxOf(counts["$apiName|$url"] ?: incoming, incoming)
        merged.put(
            org.json.JSONObject()
                .put("apiName", apiName)
                .put("url", url)
                .put("title", m["title"]?.toString() ?: "")
                .put("lastCount", last),
        )
    }
    prefs.edit().putString("subscriptions", merged.toString()).apply()
    scheduleSubscriptionWorker(merged.length() > 0)
}

internal fun MainActivity.scheduleSubscriptionWorker(hasSubs: Boolean) {
    val wm = WorkManager.getInstance(applicationContext)
    if (!hasSubs) {
        wm.cancelUniqueWork("hutatsu_sub_check")
        return
    }
    val req = PeriodicWorkRequestBuilder<SubscriptionWorker>(6, TimeUnit.HOURS)
        .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.MINUTES)
        .setConstraints(
            Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build(),
        )
        .build()
    wm.enqueueUniquePeriodicWork(
        "hutatsu_sub_check",
        ExistingPeriodicWorkPolicy.KEEP,
        req,
    )
}
