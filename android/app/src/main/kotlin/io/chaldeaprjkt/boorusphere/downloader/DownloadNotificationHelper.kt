package io.chaldeaprjkt.boorusphere.downloader

import NativeDownloadStatus
import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.chaldeaprjkt.boorusphere.R
import java.util.concurrent.ConcurrentHashMap

object DownloadNotificationHelper {
    private const val CHANNEL_ID = "boorusphere_download"
    private const val CHANNEL_NAME = "Downloads"
    private const val CHANNEL_DESCRIPTION = "Notifications for active and finished downloads"
    private const val MIN_UPDATE_INTERVAL_MS = 500L

    private val lastNotifyAt = ConcurrentHashMap<Int, Long>()

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = CHANNEL_DESCRIPTION
            setSound(null, null)
        }
        NotificationManagerCompat.from(context).createNotificationChannel(channel)
    }

    fun cancel(context: Context, primaryId: Int) {
        lastNotifyAt.remove(primaryId)
        NotificationManagerCompat.from(context).cancel(primaryId)
    }

    fun notify(
        context: Context,
        primaryId: Int,
        title: String,
        status: NativeDownloadStatus,
        progress: Int,
        intent: PendingIntent?,
        finalize: Boolean,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return
        }

        val now = System.currentTimeMillis()
        val prev = lastNotifyAt[primaryId] ?: 0L
        if (!finalize && now - prev < MIN_UPDATE_INTERVAL_MS) {
            return
        }

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setContentTitle(title)
            .setContentIntent(intent)
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)

        when (status) {
            NativeDownloadStatus.RUNNING -> {
                if (progress < 0) {
                    builder
                        .setContentText("Downloading…")
                        .setProgress(0, 0, true)
                        .setOngoing(true)
                        .setSmallIcon(android.R.drawable.stat_sys_download)
                } else if (progress == 0) {
                    builder
                        .setContentText("Starting…")
                        .setProgress(0, 0, false)
                        .setOngoing(false)
                        .setSmallIcon(R.drawable.ic_notification)
                } else {
                    builder
                        .setContentText("$progress%")
                        .setProgress(100, progress.coerceAtMost(100), false)
                        .setOngoing(true)
                        .setSmallIcon(android.R.drawable.stat_sys_download)
                }
            }

            NativeDownloadStatus.COMPLETE -> {
                builder
                    .setContentText("Download complete")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
            }

            NativeDownloadStatus.PAUSED -> {
                builder
                    .setContentText("Paused")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
            }

            NativeDownloadStatus.CANCELED -> {
                builder
                    .setContentText("Canceled")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
            }

            NativeDownloadStatus.FAILED -> {
                builder
                    .setContentText("Download failed")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
            }

            else -> {
                builder
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(R.drawable.ic_notification)
            }
        }

        try {
            NotificationManagerCompat.from(context).notify(primaryId, builder.build())
            if (finalize) {
                lastNotifyAt.remove(primaryId)
            } else {
                lastNotifyAt[primaryId] = now
            }
        } catch (_: SecurityException) {
        }
    }
}
