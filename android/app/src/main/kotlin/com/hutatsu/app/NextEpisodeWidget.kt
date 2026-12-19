package com.hutatsu.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/**
 * Next-episode countdown home-screen widget (D7). It only reads what Dart
 * last wrote through the home_widget seam (kind, title, episode line, the
 * release instant); it never touches the network or Hive. The countdown
 * text is recomputed from the stored instant on every update, and the
 * provider asks for a periodic update so the countdown stays honest
 * while the app is closed. The tap only opens the app: this widget
 * carries no title identity to deep-link with, and Dart re-gates
 * everything once inside.
 */
object NextEpisodeWidget {
    // home_widget plugin storage; Dart writes the hutatsu_next_* keys
    // there through NextEpisodeWidgetTransport's allowlist.
    private const val PREFS = "HomeWidgetPreferences"
    private const val PREFIX = "hutatsu_next_"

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
        val kind = prefs.getString(PREFIX + "kind", null)
        val views = RemoteViews(context.packageName, R.layout.widget_next_episode_wide)
        val airsAtMs = prefs.getString(PREFIX + "airsAtMs", null)?.toLongOrNull() ?: 0L
        val episode = prefs.getInt(PREFIX + "episode", 0)
        val live = (kind == "titled" || kind == "generic") &&
            episode >= 1 && airsAtMs > System.currentTimeMillis()
        if (live) {
            views.setTextViewText(
                R.id.widget_title,
                prefs.getString(PREFIX + "title", null)
                    ?: context.getString(R.string.widget_next_label),
            )
            views.setTextViewText(R.id.widget_sub, countdownLine(context, episode, airsAtMs))
            views.setViewVisibility(R.id.widget_countdown, View.VISIBLE)
            views.setTextViewText(R.id.widget_countdown, countdownText(airsAtMs))
        } else {
            // Empty, cleared, expired or never written: the honest
            // nothing-scheduled state, with no trace of a previous
            // identity's episode.
            views.setTextViewText(
                R.id.widget_title,
                context.getString(R.string.widget_next_empty_title),
            )
            views.setTextViewText(
                R.id.widget_sub,
                context.getString(R.string.widget_next_empty_sub),
            )
            views.setViewVisibility(R.id.widget_countdown, View.GONE)
        }
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        if (launch != null) {
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context, 7, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        }
        return views
    }

    /** "Episode 12" — the number only; the countdown rides beside it. */
    private fun countdownLine(context: Context, episode: Int, airsAtMs: Long): String {
        val whenText = android.text.format.DateFormat.getTimeFormat(context)
            .format(java.util.Date(airsAtMs))
        val dayText = android.text.format.DateFormat.getMediumDateFormat(context)
            .format(java.util.Date(airsAtMs))
        return context.getString(R.string.widget_next_episode_line, episode, dayText, whenText)
    }

    /**
     * Coarse countdown, mirroring Dart's airsIn: the airing time is only
     * accurate to the minute, so a seconds tick would be false precision.
     * Minutes round up so "59 seconds left" never reads as zero while the
     * episode is still unreleased.
     */
    private fun countdownText(airsAtMs: Long): String {
        val remainingMs = airsAtMs - System.currentTimeMillis()
        if (remainingMs <= 0) return "now"
        val totalMinutes = (remainingMs / 60000L) + if (remainingMs % 60000L == 0L) 0 else 1
        val days = totalMinutes / 1440
        val hours = (totalMinutes % 1440) / 60
        val mins = totalMinutes % 60
        return when {
            days > 0 -> "${days}d ${hours}h"
            hours > 0 -> "${hours}h ${mins}m"
            else -> "${mins}m"
        }
    }
}

class NextEpisodeWidgetWide : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        NextEpisodeWidget.refresh(context)

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, newOptions: android.os.Bundle,
    ) = NextEpisodeWidget.refresh(context)
}
