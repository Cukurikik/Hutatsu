package com.hutatsu.app

import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.tv.TvContract
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Android TV Watch Next row + Leanback preview channel for
 * Continue Watching (Audit Skills C8).
 *
 * No androidx.tvprovider dependency: raw [TvContract] (API 26+)
 * is enough and pub/Gradle caches here carry no tvprovider.
 * Dart owns the privacy gate and sends the complete desired
 * program set (or purge); this side only writes what Dart
 * approved, re-validating that every intent URI is a
 * hutatsu://open deep link before it reaches the launcher.
 *
 * The last approved payload is cached in private prefs so the
 * INITIALIZE_PROGRAMS receiver can republish after the system
 * wipes provider data. Purge clears the cache first, so a
 * logged-out / switched / deleted profile can never be
 * resurrected by the receiver.
 */
object WatchNextChannel {
    private const val PREFS = "watch_next_channel"
    private const val KEY_PAYLOAD = "payload"
    private const val CHANNEL_INTERNAL_ID = "hutatsu-continue"

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "hutatsu/watch_next").setMethodCallHandler { call, result ->
            when (call.method) {
                "sync" -> {
                    val name = call.argument<String>("channelName") ?: "Continue Watching"
                    val programs = call.argument<List<Map<String, Any?>>>("programs")
                        ?: emptyList()
                    Thread {
                        try {
                            sync(context, name, programs)
                            Handler(Looper.getMainLooper()).post { result.success(null) }
                        } catch (e: Exception) {
                            Handler(Looper.getMainLooper()).post {
                                result.error("watch_next_sync", e.message, null)
                            }
                        }
                    }.start()
                }
                "purge" -> {
                    Thread {
                        try {
                            purge(context)
                            Handler(Looper.getMainLooper()).post { result.success(null) }
                        } catch (e: Exception) {
                            Handler(Looper.getMainLooper()).post {
                                result.error("watch_next_purge", e.message, null)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun supported(): Boolean = Build.VERSION.SDK_INT >= 26

    @Synchronized
    fun sync(context: Context, channelName: String, programs: List<Map<String, Any?>>) {
        if (!supported()) return
        // Cache first: if the process dies mid-write, the receiver
        // republishes the same approved set, never a stale one.
        val cache = JSONObject()
            .put("channelName", channelName)
            .put("programs", JSONArray(programs.map { JSONObject(it) }))
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_PAYLOAD, cache.toString()).apply()
        val approved = programs.filter { isApproved(it) }
        val channelId = ensureChannel(context, channelName)
        replacePreviewPrograms(context, channelId, approved)
        replaceWatchNextPrograms(context, approved)
    }

    @Synchronized
    fun purge(context: Context) {
        // Cache first: from here on the receiver has nothing to
        // resurrect, even if a delete below fails.
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().clear().apply()
        if (!supported()) return
        val resolver = context.contentResolver
        resolver.delete(TvContract.WatchNextPrograms.CONTENT_URI, null, null)
        resolver.delete(TvContract.PreviewPrograms.CONTENT_URI, null, null)
        resolver.delete(TvContract.Channels.CONTENT_URI, null, null)
    }

    /** Republish the cached approved set (INITIALIZE_PROGRAMS). */
    @Synchronized
    fun republish(context: Context) {
        if (!supported()) return
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_PAYLOAD, null) ?: return
        try {
            val cache = JSONObject(raw)
            val name = cache.optString("channelName", "Continue Watching")
            val array = cache.optJSONArray("programs") ?: JSONArray()
            val programs = (0 until array.length()).map { i ->
                val o = array.getJSONObject(i)
                o.keys().asSequence().associateWith { k -> o.opt(k) }
            }
            val approved = programs.filter { isApproved(it) }
            val channelId = ensureChannel(context, name)
            replacePreviewPrograms(context, channelId, approved)
            replaceWatchNextPrograms(context, approved)
        } catch (_: Exception) {
            // Corrupt cache: publish nothing rather than guessing.
        }
    }

    private fun isApproved(p: Map<String, Any?>): Boolean {
        val intent = p["intentUri"] as? String ?: return false
        val uri = Uri.parse(intent)
        if (uri.scheme != "hutatsu" || uri.host != "open") return false
        val title = p["title"] as? String ?: return false
        if (title.isBlank()) return false
        val id = p["internalId"] as? String ?: return false
        return id.isNotBlank()
    }

    private fun ensureChannel(context: Context, name: String): Long {
        val resolver = context.contentResolver
        resolver.query(
            TvContract.Channels.CONTENT_URI,
            arrayOf(TvContract.Channels._ID, TvContract.Channels.COLUMN_INTERNAL_PROVIDER_ID),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                if (c.getString(1) == CHANNEL_INTERNAL_ID) return c.getLong(0)
            }
        }
        val values = ContentValues().apply {
            put(TvContract.Channels.COLUMN_TYPE, TvContract.Channels.TYPE_PREVIEW)
            put(TvContract.Channels.COLUMN_DISPLAY_NAME, name)
            put(TvContract.Channels.COLUMN_INTERNAL_PROVIDER_ID, CHANNEL_INTERNAL_ID)
            put(TvContract.Channels.COLUMN_APP_LINK_INTENT_URI, "hutatsu://open")
            put(TvContract.Channels.COLUMN_BROWSABLE, 1)
        }
        val uri = resolver.insert(TvContract.Channels.CONTENT_URI, values)
            ?: throw IllegalStateException("preview channel insert rejected")
        return ContentUris.parseId(uri)
    }

    private fun programValues(p: Map<String, Any?>): ContentValues {
        val episode = (p["episodeNumber"] as? Number)?.toDouble()
        return ContentValues().apply {
            put(TvContract.PreviewPrograms.COLUMN_INTERNAL_PROVIDER_ID, p["internalId"] as String)
            put(TvContract.PreviewPrograms.COLUMN_TYPE, TvContract.PreviewPrograms.TYPE_TV_EPISODE)
            put(TvContract.PreviewPrograms.COLUMN_TITLE, p["title"] as String)
            put(
                TvContract.PreviewPrograms.COLUMN_EPISODE_TITLE,
                p["episodeTitle"] as? String ?: "",
            )
            if (episode != null) {
                put(
                    TvContract.PreviewPrograms.COLUMN_EPISODE_DISPLAY_NUMBER,
                    if (episode == episode.toInt().toDouble()) {
                        episode.toInt().toString()
                    } else {
                        episode.toString()
                    },
                )
            }
            (p["posterUri"] as? String)?.let {
                put(TvContract.PreviewPrograms.COLUMN_POSTER_ART_URI, it)
            }
            put(TvContract.PreviewPrograms.COLUMN_INTENT_URI, p["intentUri"] as String)
            put(
                TvContract.PreviewPrograms.COLUMN_DURATION_MILLIS,
                (p["durationMillis"] as? Number)?.toInt() ?: 0,
            )
        }
    }

    private fun replacePreviewPrograms(
        context: Context,
        channelId: Long,
        programs: List<Map<String, Any?>>,
    ) {
        val resolver = context.contentResolver
        val existing = mutableMapOf<String, Long>()
        resolver.query(
            TvContract.PreviewPrograms.CONTENT_URI,
            arrayOf(
                TvContract.PreviewPrograms._ID,
                TvContract.PreviewPrograms.COLUMN_INTERNAL_PROVIDER_ID,
            ),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                c.getString(1)?.let { existing[it] = c.getLong(0) }
            }
        }
        val wanted = programs.map { it["internalId"] as String }.toSet()
        for ((id, rowId) in existing) {
            if (id !in wanted) {
                resolver.delete(
                    ContentUris.withAppendedId(
                        TvContract.PreviewPrograms.CONTENT_URI, rowId,
                    ),
                    null, null,
                )
            }
        }
        for (p in programs) {
            val values = programValues(p).apply {
                put(TvContract.PreviewPrograms.COLUMN_CHANNEL_ID, channelId)
            }
            val rowId = existing[p["internalId"] as String]
            if (rowId != null) {
                resolver.update(
                    ContentUris.withAppendedId(
                        TvContract.PreviewPrograms.CONTENT_URI, rowId,
                    ),
                    values, null, null,
                )
            } else {
                resolver.insert(TvContract.PreviewPrograms.CONTENT_URI, values)
            }
        }
    }

    private fun replaceWatchNextPrograms(
        context: Context,
        programs: List<Map<String, Any?>>,
    ) {
        val resolver = context.contentResolver
        val existing = mutableMapOf<String, Long>()
        resolver.query(
            TvContract.WatchNextPrograms.CONTENT_URI,
            arrayOf(
                TvContract.WatchNextPrograms._ID,
                TvContract.WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_ID,
            ),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                c.getString(1)?.let { existing[it] = c.getLong(0) }
            }
        }
        val wanted = programs.map { it["internalId"] as String }.toSet()
        for ((id, rowId) in existing) {
            if (id !in wanted) {
                resolver.delete(
                    ContentUris.withAppendedId(
                        TvContract.WatchNextPrograms.CONTENT_URI, rowId,
                    ),
                    null, null,
                )
            }
        }
        for (p in programs) {
            // Column names are shared strings with PreviewPrograms;
            // WatchNextPrograms adds watch-next type + engagement.
            val values = programValues(p).apply {
                put(
                    TvContract.WatchNextPrograms.COLUMN_WATCH_NEXT_TYPE,
                    TvContract.WatchNextPrograms.WATCH_NEXT_TYPE_CONTINUE,
                )
                put(
                    TvContract.WatchNextPrograms.COLUMN_LAST_ENGAGEMENT_TIME_UTC_MILLIS,
                    (p["lastEngagementMillis"] as? Number)?.toLong()
                        ?: System.currentTimeMillis(),
                )
                put(
                    TvContract.WatchNextPrograms.COLUMN_LAST_PLAYBACK_POSITION_MILLIS,
                    (p["playbackPositionMillis"] as? Number)?.toInt() ?: 0,
                )
                put(TvContract.WatchNextPrograms.COLUMN_BROWSABLE, 1)
            }
            val rowId = existing[p["internalId"] as String]
            if (rowId != null) {
                resolver.update(
                    ContentUris.withAppendedId(
                        TvContract.WatchNextPrograms.CONTENT_URI, rowId,
                    ),
                    values, null, null,
                )
            } else {
                resolver.insert(TvContract.WatchNextPrograms.CONTENT_URI, values)
            }
        }
    }
}

/**
 * The system asks apps to (re)publish preview/Watch Next
 * programs after provider data is initialized or wiped.
 * Republishes only the last Dart-approved cached set; after a
 * purge the cache is empty and this publishes nothing.
 */
class WatchNextInitReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        // Exported for the system INITIALIZE_PROGRAMS broadcast only;
        // anything else (a forged explicit intent from another app)
        // must not trigger a republish.
        if (intent?.action != "android.media.tv.action.INITIALIZE_PROGRAMS") return
        Thread { WatchNextChannel.republish(context.applicationContext) }.start()
    }
}
