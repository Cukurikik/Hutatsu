package com.hutatsu.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/**
 * Minimal foreground service whose ONLY job is to keep the app process alive
 * while a torrent download is running, so [TorrentDownloadEngine]'s session +
 * threads keep going when the app is backgrounded/closed. It owns no torrent
 * logic. Started/stopped by the engine on the active-download count 0↔1.
 */
class TorrentDownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val n = buildNotification()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTI_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTI_ID, n)
        }
        return START_STICKY
    }

    // AY60: Android 15 caps dataSync foreground services; when the
    // system timeout fires the service must stop itself promptly or
    // the app is killed with a foreground-service timeout. The
    // native engine keeps its own state and resumes on next start.
    override fun onTimeout(startId: Int) {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun buildNotification(): Notification {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CHANNEL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL, "Torrent downloads",
                        NotificationManager.IMPORTANCE_LOW,
                    ),
                )
            }
        }
        return NotificationCompat.Builder(this, CHANNEL)
            .setContentTitle("Downloading torrents…")
            .setSmallIcon(R.drawable.ic_launcher_torii_mono)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    companion object {
        private const val CHANNEL = "torrent_downloads"
        private const val NOTI_ID = 4201
    }
}
