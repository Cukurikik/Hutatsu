package com.hutatsu.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Next-episode countdown home-screen widget. It only reads what Dart
 * last pushed (kind, episode, air instant, and a title only after an
 * explicit per-identity opt-in); it never touches the network. The
 * countdown text is recomputed from the stored instant on every
 * refresh, including the platform's periodic update, so it stays
 * honest while the app is closed. Tapping only opens the app: the
 * widget carries no title identity to deep-link with, and Dart
 * re-applies the privacy gate inside.
 */
object NextEpisodeWidget {
    private const val PREFS = "next_episode_widget"

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "hutatsu/next_episode_widget")
            .setMethodCallHandler { call, result ->
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                when (call.method) {
                    "update" -> {
                        val kind = call.argument<String>("kind")
                        val episode = call.argument<Int>("episode") ?: 0
                        val airsAtMs =
                            call.argument<String>("airsAtMs")?.toLongOrNull()
                        val title = call.argument<String>("title")
                            ?.takeIf { it.isNotBlank() }
                        val editor = prefs.edit().clear()
                        when {
                            kind == "empty" ->
                                editor.putString("kind", "empty")
                            (kind == "generic" || kind == "titled") &&
                                episode >= 1 && airsAtMs != null -> {
                                // A titled push without a title downgrades
                                // to generic; generic never stores a title.
                                val titled = kind == "titled" && title != null
                                editor.putString(
                                    "kind", if (titled) "titled" else "generic",
                                )
                                editor.putInt("episode", episode)
                                editor.putLong("airsAtMs", airsAtMs)
                                if (titled) editor.putString("title", title)
                            }
                            else -> Unit // unknown/malformed: stay cleared
                        }
                        editor.apply()
                        refresh(context)
                        result.success(null)
                    }
                    "clear" -> {
                        prefs.edit().clear().apply()
                        refresh(context)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    fun refresh(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        for (id in mgr.getAppWidgetIds(
            ComponentName(context, NextEpisodeWidgetWide::class.java),
        )) {
            mgr.updateAppWidget(id, build(context))
        }
    }

    private fun build(context: Context): RemoteViews {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val kind = prefs.getString("kind", null)
        val episode = prefs.getInt("episode", 0)
        val airsAtMs = prefs.getLong("airsAtMs", 0L)
        val title = prefs.getString("title", null)
        val views = RemoteViews(
            context.packageName, R.layout.widget_next_episode_wide,
        )
        views.setTextViewText(
            R.id.next_label, context.getString(R.string.widget_next_label),
        )
        when {
            (kind == "generic" || kind == "titled") &&
                episode >= 1 && airsAtMs > 0L -> {
                views.setTextViewText(
                    R.id.next_title,
                    if (kind == "titled" && !title.isNullOrBlank()) title
                    else "Episode $episode",
                )
                views.setTextViewText(
                    R.id.next_sub,
                    "Episode $episode · ${countdown(airsAtMs)}",
                )
            }
            else -> {
                views.setTextViewText(
                    R.id.next_title,
                    context.getString(R.string.widget_next_empty_title),
                )
                views.setTextViewText(
                    R.id.next_sub,
                    context.getString(R.string.widget_next_empty_sub),
                )
            }
        }
        val launch = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
        if (launch != null) {
            views.setOnClickPendingIntent(
                R.id.next_root,
                PendingIntent.getActivity(
                    context, 7, launch.addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    ),
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        }
        return views
    }

    /** Minutes rounded up, mirroring the Dart countdown label. */
    private fun countdown(airsAtMs: Long): String {
        val diffMs = airsAtMs - System.currentTimeMillis()
        if (diffMs <= 0L) return "Airing now"
        val minutes = (diffMs + 59_999L) / 60_000L
        if (minutes < 60L) return "in ${minutes}m"
        val hours = minutes / 60L
        if (hours < 24L) return "in ${hours}h ${minutes % 60L}m"
        return "in ${hours / 24L}d ${hours % 24L}h"
    }
}

class NextEpisodeWidgetWide : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        NextEpisodeWidget.refresh(context)
}
