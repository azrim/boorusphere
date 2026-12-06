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
    private const val CHANNEL_PROGRESS_ID = "boorusphere_download_progress"
    private const val CHANNEL_PROGRESS_NAME = "Download progress"
    private const val CHANNEL_PROGRESS_DESCRIPTION = "Progress notifications for active downloads"

    private const val CHANNEL_STATUS_ID = "boorusphere_download_status"
    private const val CHANNEL_STATUS_NAME = "Download status"
    private const val CHANNEL_STATUS_DESCRIPTION = "Completion and failure notifications for downloads"

    private const val MIN_UPDATE_INTERVAL_MS = 500L
    private const val SYNTHETIC_ID_OFFSET = 100_000

    private val lastNotifyAt = ConcurrentHashMap<Int, Long>()

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = NotificationManagerCompat.from(context)
        val progressChannel = NotificationChannel(
            CHANNEL_PROGRESS_ID,
            CHANNEL_PROGRESS_NAME,
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = CHANNEL_PROGRESS_DESCRIPTION
            setSound(null, null)
            enableVibration(false)
        }
        val statusChannel = NotificationChannel(
            CHANNEL_STATUS_ID,
            CHANNEL_STATUS_NAME,
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = CHANNEL_STATUS_DESCRIPTION
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannels(listOf(progressChannel, statusChannel))
    }

    fun syntheticIdFor(id: String): Int {
        return (id.hashCode() and 0x3FFFFFFF) + SYNTHETIC_ID_OFFSET
    }

    fun buildOpenPendingIntent(
        context: Context,
        notificationId: Int,
        filePath: String,
        contentType: String?,
    ): PendingIntent? {
        val intent = DownloadFileIntent.validatedFileIntent(context, filePath, contentType)
            ?: return null
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_CANCEL_CURRENT
        }
        return PendingIntent.getActivity(context, notificationId, intent, flags)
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
        subtitle: String? = null,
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

        val isTerminal = status == NativeDownloadStatus.COMPLETE ||
            status == NativeDownloadStatus.FAILED ||
            status == NativeDownloadStatus.CANCELED
        val channelId = if (isTerminal) CHANNEL_STATUS_ID else CHANNEL_PROGRESS_ID

        val builder = NotificationCompat.Builder(context, channelId)
            .setContentTitle(title)
            .setContentIntent(intent)
            .setOnlyAlertOnce(!isTerminal)
            .setAutoCancel(isTerminal)
            .setPriority(
                if (isTerminal) {
                    NotificationCompat.PRIORITY_DEFAULT
                } else {
                    NotificationCompat.PRIORITY_LOW
                },
            )

        when (status) {
            NativeDownloadStatus.ENQUEUED -> {
                builder
                    .setContentText(subtitle ?: "Starting…")
                    .setProgress(0, 0, true)
                    .setOngoing(true)
                    .setSilent(true)
                    .setSmallIcon(android.R.drawable.stat_sys_download)
            }

            NativeDownloadStatus.RUNNING -> {
                if (progress < 0) {
                    builder
                        .setContentText(subtitle ?: "Downloading…")
                        .setProgress(0, 0, true)
                        .setOngoing(true)
                        .setSilent(true)
                        .setSmallIcon(android.R.drawable.stat_sys_download)
                } else if (progress == 0) {
                    builder
                        .setContentText(subtitle ?: "Starting…")
                        .setProgress(0, 0, true)
                        .setOngoing(true)
                        .setSilent(true)
                        .setSmallIcon(android.R.drawable.stat_sys_download)
                } else {
                    builder
                        .setContentText(subtitle ?: "$progress%")
                        .setProgress(100, progress.coerceAtMost(100), false)
                        .setOngoing(true)
                        .setSilent(true)
                        .setSmallIcon(android.R.drawable.stat_sys_download)
                }
            }

            NativeDownloadStatus.COMPLETE -> {
                builder
                    .setContentText(subtitle ?: "Download complete")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
            }

            NativeDownloadStatus.PAUSED -> {
                val clamped = progress.coerceIn(0, 100)
                builder
                    .setContentText(subtitle ?: "Paused")
                    .setProgress(if (clamped > 0) 100 else 0, clamped, false)
                    .setOngoing(false)
                    .setSilent(true)
                    .setSmallIcon(R.drawable.ic_notification)
            }

            NativeDownloadStatus.CANCELED -> {
                builder
                    .setContentText(subtitle ?: "Canceled")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(R.drawable.ic_notification)
            }

            NativeDownloadStatus.FAILED -> {
                builder
                    .setContentText(subtitle ?: "Download failed")
                    .setProgress(0, 0, false)
                    .setOngoing(false)
                    .setSmallIcon(android.R.drawable.stat_notify_error)
            }

            else -> {
                builder
                    .setContentText(subtitle)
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
