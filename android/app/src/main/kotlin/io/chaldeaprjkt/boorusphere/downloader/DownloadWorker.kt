package io.chaldeaprjkt.boorusphere.downloader

import NativeDownloadStatus
import android.app.PendingIntent
import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import androidx.work.WorkInfo
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.util.Locale

class DownloadWorker(context: Context, params: WorkerParameters) : Worker(context, params) {

    @Volatile
    private var activeConn: HttpURLConnection? = null

    private var lastProgress = 0
    private var primaryId = 0
    private var showNotification = false
    private var openFileFromNotification = false

    override fun onStopped() {
        try {
            activeConn?.disconnect()
        } catch (_: Exception) {
        }
        val taskId = id.toString()
        val taskDao = DownloadTaskDao(DownloadTaskDbHelper.getInstance(applicationContext))
        val task = taskDao.loadTask(taskId) ?: return
        if (task.status == NativeDownloadStatus.ENQUEUED && task.resumable) {
            taskDao.updateStatusAndProgress(taskId, NativeDownloadStatus.PAUSED, task.progress)
            if (inputData.getBoolean(ARG_SHOW_NOTIFICATION, false)) {
                DownloadNotificationHelper.ensureChannel(applicationContext)
                DownloadNotificationHelper.notify(
                    context = applicationContext,
                    primaryId = task.primaryId,
                    title = task.fileName ?: task.url,
                    status = NativeDownloadStatus.PAUSED,
                    progress = task.progress,
                    intent = null,
                    finalize = true,
                )
            }
            NativeDownloaderBridge.notifyProgress(
                taskId,
                NativeDownloadStatus.PAUSED,
                task.progress,
            )
        }
    }

    override fun doWork(): Result {
        val taskId = id.toString()
        val taskDao = DownloadTaskDao(DownloadTaskDbHelper.getInstance(applicationContext))
        val task = taskDao.loadTask(taskId)
        if (task == null || task.status == NativeDownloadStatus.CANCELED) {
            return Result.success()
        }

        val url = inputData.getString(ARG_URL) ?: task.url
        val savedDir = inputData.getString(ARG_SAVED_DIR) ?: task.savedDir
        var actualFileName = inputData.getString(ARG_FILE_NAME) ?: task.fileName
        val isResume = inputData.getBoolean(ARG_IS_RESUME, false) || runAttemptCount > 0
        showNotification = inputData.getBoolean(ARG_SHOW_NOTIFICATION, task.showNotification)
        openFileFromNotification =
            inputData.getBoolean(ARG_OPEN_FILE_FROM_NOTIFICATION, task.openFileFromNotification)
        primaryId = task.primaryId
        lastProgress = task.progress

        if (showNotification) {
            DownloadNotificationHelper.ensureChannel(applicationContext)
        }

        if (isStopped) {
            return finishStopped(taskDao, taskId, actualFileName ?: url, null)
        }

        publish(
            taskDao = taskDao,
            taskId = taskId,
            title = actualFileName ?: url,
            status = NativeDownloadStatus.RUNNING,
            progress = lastProgress,
            intent = null,
            finalize = false,
        )

        var currentUrl = url
        val initialUrl = URL(url)
        var redirectCount = 0
        var conn: HttpURLConnection? = null
        var inputStream: InputStream? = null
        var outputStream: OutputStream? = null
        var savedFilePath: String? = null
        var downloadedBytes = 0L

        try {
            var responseCode: Int
            var effectiveResume = isResume
            while (true) {
                if (isStopped) {
                    return finishStopped(
                        taskDao,
                        taskId,
                        actualFileName ?: currentUrl,
                        savedFilePath,
                    )
                }

                val targetUrl = URL(currentUrl)
                val scheme = targetUrl.protocol.lowercase(Locale.US)
                if (scheme != "http" && scheme != "https") {
                    throw IOException("Unsupported redirect scheme: ${targetUrl.protocol}")
                }
                if (initialUrl.protocol.equals("https", ignoreCase = true) && scheme != "https") {
                    throw IOException("Refusing HTTPS to HTTP redirect")
                }
                val sameOrigin = isSameOrigin(initialUrl, targetUrl)

                conn = (targetUrl.openConnection() as HttpURLConnection).apply {
                    connectTimeout = CONNECT_TIMEOUT_MS
                    readTimeout = READ_TIMEOUT_MS
                    instanceFollowRedirects = false
                    setRequestProperty("User-Agent", DEFAULT_USER_AGENT)
                    for ((key, value) in task.parsedHeaders()) {
                        if (!sameOrigin && isSensitiveHeader(key)) {
                            continue
                        }
                        setRequestProperty(key, value)
                    }
                    doInput = true
                }
                activeConn = conn

                if (effectiveResume && !actualFileName.isNullOrEmpty()) {
                    val partial = File(savedDir, actualFileName)
                    if (partial.exists() && partial.length() > 0L) {
                        downloadedBytes = partial.length()
                        conn.setRequestProperty("Accept-Encoding", "identity")
                        conn.setRequestProperty("Range", "bytes=$downloadedBytes-")
                    } else {
                        downloadedBytes = 0L
                        effectiveResume = false
                    }
                } else {
                    downloadedBytes = 0L
                }

                responseCode = conn.responseCode
                if (isRedirect(responseCode)) {
                    val location = conn.getHeaderField("Location")
                        ?: throw IOException("Redirect without Location header")
                    redirectCount++
                    if (redirectCount > MAX_REDIRECTS) {
                        conn.disconnect()
                        activeConn = null
                        throw IOException("Too many redirects")
                    }
                    currentUrl = URL(targetUrl, location).toExternalForm()
                    conn.disconnect()
                    activeConn = null
                    continue
                }
                break
            }

            if (isStopped) {
                return finishStopped(taskDao, taskId, actualFileName ?: currentUrl, savedFilePath)
            }

            val isPartialResponse = effectiveResume && responseCode == HttpURLConnection.HTTP_PARTIAL
            if (responseCode != HttpURLConnection.HTTP_OK && !isPartialResponse) {
                if (!isStopped) {
                    publishFailure(taskDao, taskId, actualFileName ?: currentUrl, savedDir, actualFileName)
                    return Result.failure()
                }
                return finishStopped(taskDao, taskId, actualFileName ?: currentUrl, savedFilePath)
            }

            val contentType = conn.contentType
            val contentLength = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                conn.contentLengthLong
            } else {
                conn.contentLength.toLong()
            }

            if (!isPartialResponse) {
                downloadedBytes = 0L
                if (lastProgress != 0) {
                    lastProgress = 0
                    publish(
                        taskDao = taskDao,
                        taskId = taskId,
                        title = actualFileName ?: currentUrl,
                        status = NativeDownloadStatus.RUNNING,
                        progress = 0,
                        intent = null,
                        finalize = false,
                    )
                }
            }

            if (actualFileName.isNullOrEmpty()) {
                actualFileName = resolveFileName(
                    url = currentUrl,
                    disposition = conn.getHeaderField("Content-Disposition"),
                    contentType = contentType,
                )
            }
            if (actualFileName.isEmpty()) {
                throw IOException("Could not determine output file name")
            }

            taskDao.updateFileMetadata(taskId, actualFileName, contentType)

            val live = taskDao.loadTask(taskId)
            if (live == null || live.status == NativeDownloadStatus.CANCELED || isStopped) {
                return finishStopped(taskDao, taskId, actualFileName, null)
            }

            val dir = File(savedDir)
            if (!dir.exists()) {
                dir.mkdirs()
            }
            val targetFile = File(dir, actualFileName)
            savedFilePath = targetFile.absolutePath

            inputStream = conn.inputStream
            outputStream = FileOutputStream(targetFile, isPartialResponse)

            var totalBytes = downloadedBytes
            val buffer = ByteArray(BUFFER_SIZE)
            while (!isStopped) {
                val bytesRead = inputStream.read(buffer)
                if (bytesRead == -1) break
                outputStream.write(buffer, 0, bytesRead)
                totalBytes += bytesRead.toLong()

                val progress = if (contentLength > 0L) {
                    ((totalBytes * 100L) / (contentLength + downloadedBytes)).toInt().coerceIn(0, 100)
                } else {
                    -1
                }

                if (shouldEmitProgress(progress)) {
                    lastProgress = progress
                    publish(
                        taskDao = taskDao,
                        taskId = taskId,
                        title = actualFileName,
                        status = NativeDownloadStatus.RUNNING,
                        progress = progress,
                        intent = null,
                        finalize = false,
                    )
                }
            }
            outputStream.flush()

            if (isStopped) {
                return finishStopped(taskDao, taskId, actualFileName, savedFilePath)
            }

            val contentEncoding = conn.contentEncoding?.trim()
            val isIdentityEncoding = contentEncoding.isNullOrEmpty() ||
                contentEncoding.equals("identity", ignoreCase = true)
            if (contentLength > 0L &&
                isIdentityEncoding &&
                totalBytes < downloadedBytes + contentLength
            ) {
                publishFailure(taskDao, taskId, actualFileName, savedDir, actualFileName)
                return Result.failure()
            }

            if (isMediaMime(contentType) && isExternalStoragePath(savedFilePath)) {
                val mime = contentType?.substringBefore(';')?.trim()
                MediaScannerConnection.scanFile(
                    applicationContext,
                    arrayOf(savedFilePath),
                    if (mime.isNullOrEmpty()) null else arrayOf(mime),
                    null,
                )
            }

            val pendingIntent = if (openFileFromNotification) {
                runCatching {
                    DownloadNotificationHelper.buildOpenPendingIntent(
                        context = applicationContext,
                        notificationId = primaryId,
                        filePath = savedFilePath,
                        contentType = contentType,
                    )
                }.getOrNull()
            } else {
                null
            }

            if (isStopped) {
                return finishStopped(taskDao, taskId, actualFileName, savedFilePath)
            }

            publish(
                taskDao = taskDao,
                taskId = taskId,
                title = actualFileName,
                status = NativeDownloadStatus.COMPLETE,
                progress = 100,
                intent = pendingIntent,
                finalize = true,
            )
            return Result.success()
        } catch (_: IOException) {
            if (isStopped) {
                return finishStopped(taskDao, taskId, actualFileName ?: currentUrl, savedFilePath)
            }
            publishFailure(taskDao, taskId, actualFileName ?: currentUrl, savedDir, actualFileName)
            return Result.failure()
        } catch (_: Exception) {
            if (isStopped) {
                return finishStopped(taskDao, taskId, actualFileName ?: currentUrl, savedFilePath)
            }
            publishFailure(taskDao, taskId, actualFileName ?: currentUrl, savedDir, actualFileName)
            return Result.failure()
        } finally {
            activeConn = null
            try {
                outputStream?.close()
            } catch (_: IOException) {
            }
            try {
                inputStream?.close()
            } catch (_: IOException) {
            }
            try {
                conn?.disconnect()
            } catch (_: Exception) {
            }
        }
    }

    private fun finishStopped(
        taskDao: DownloadTaskDao,
        taskId: String,
        title: String,
        savedFilePath: String?,
    ): Result {
        val current = taskDao.loadTask(taskId)
        if (current == null) {
            deleteQuietly(savedFilePath)
            return Result.success()
        }

        val progress = lastProgress.coerceIn(-1, 100)
        if (current.status == NativeDownloadStatus.CANCELED) {
            return finishCanceled(taskDao, taskId, title, savedFilePath, progress)
        }

        // Pause stops the work through the same cancelWorkById as a cancel, so
        // the stop reason reads "cancelled by app" for both. The resumable flag
        // pause wrote before stopping is what tells them apart, so it is read
        // before the stop reason.
        if (current.resumable) {
            publish(
                taskDao = taskDao,
                taskId = taskId,
                title = title,
                status = NativeDownloadStatus.PAUSED,
                progress = progress,
                intent = null,
                finalize = true,
            )
            return Result.success()
        }

        if (isCanceledStopReason()) {
            return finishCanceled(taskDao, taskId, title, savedFilePath, progress)
        }

        // WorkManager stopped the worker for a transient constraint or OS preemption;
        // keep partial bytes and requeue for automatic retry.
        publish(
            taskDao = taskDao,
            taskId = taskId,
            title = title,
            status = NativeDownloadStatus.ENQUEUED,
            progress = progress,
            intent = null,
            finalize = false,
        )
        return Result.retry()
    }

    private fun finishCanceled(
        taskDao: DownloadTaskDao,
        taskId: String,
        title: String,
        savedFilePath: String?,
        progress: Int,
    ): Result {
        deleteQuietly(savedFilePath)
        publish(
            taskDao = taskDao,
            taskId = taskId,
            title = title,
            status = NativeDownloadStatus.CANCELED,
            progress = progress,
            intent = null,
            finalize = true,
        )
        return Result.success()
    }

    private fun isCanceledStopReason(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            stopReason == WorkInfo.STOP_REASON_CANCELLED_BY_APP
    }

    private fun deleteQuietly(path: String?) {
        if (path.isNullOrEmpty()) return
        val file = File(path)
        if (file.exists()) {
            file.delete()
        }
    }

    private fun publishFailure(
        taskDao: DownloadTaskDao,
        taskId: String,
        title: String,
        savedDir: String,
        fileName: String?,
    ) {
        val current = taskDao.loadTask(taskId)
        if (current == null) {
            if (!fileName.isNullOrEmpty()) {
                deleteQuietly(File(savedDir, fileName).absolutePath)
            }
            return
        }
        if (!current.resumable && !fileName.isNullOrEmpty()) {
            val file = File(savedDir, fileName)
            if (file.exists()) {
                file.delete()
            }
        }
        publish(
            taskDao = taskDao,
            taskId = taskId,
            title = title,
            status = NativeDownloadStatus.FAILED,
            progress = lastProgress.coerceIn(-1, 100),
            intent = null,
            finalize = true,
        )
    }

    private fun publish(
        taskDao: DownloadTaskDao,
        taskId: String,
        title: String,
        status: NativeDownloadStatus,
        progress: Int,
        intent: PendingIntent?,
        finalize: Boolean,
    ) {
        val current = taskDao.loadTask(taskId) ?: return
        if (current.status == NativeDownloadStatus.CANCELED &&
            status != NativeDownloadStatus.CANCELED
        ) {
            return
        }
        val updated = taskDao.updateStatusAndProgress(taskId, status, progress)
        if (updated <= 0) return
        if (showNotification) {
            DownloadNotificationHelper.notify(
                context = applicationContext,
                primaryId = primaryId,
                title = title,
                status = status,
                progress = progress,
                intent = intent,
                finalize = finalize,
            )
        }
        NativeDownloaderBridge.notifyProgress(taskId, status, progress)
    }

    private fun shouldEmitProgress(progress: Int): Boolean {
        if (progress < 0) return lastProgress >= 0
        if (progress <= lastProgress) return false
        return lastProgress <= 0 ||
            progress == 100 ||
            progress >= lastProgress + PROGRESS_STEP
    }

    private fun isSameOrigin(a: URL, b: URL): Boolean {
        if (!a.protocol.equals(b.protocol, ignoreCase = true)) return false
        if (!a.host.equals(b.host, ignoreCase = true)) return false
        return effectivePort(a) == effectivePort(b)
    }

    private fun effectivePort(url: URL): Int {
        if (url.port != -1) return url.port
        return when (url.protocol.lowercase(Locale.US)) {
            "https" -> 443
            "http" -> 80
            else -> url.defaultPort
        }
    }

    private fun isSensitiveHeader(name: String): Boolean {
        val lower = name.lowercase(Locale.US)
        return lower == "cookie" ||
            lower == "authorization" ||
            lower == "proxy-authorization"
    }

    private fun isRedirect(code: Int): Boolean {
        return code == HttpURLConnection.HTTP_MOVED_PERM ||
            code == HttpURLConnection.HTTP_MOVED_TEMP ||
            code == HttpURLConnection.HTTP_SEE_OTHER ||
            code == 307 ||
            code == 308
    }

    private fun isMediaMime(contentType: String?): Boolean {
        val mime = contentType?.substringBefore(';')?.trim()?.lowercase(Locale.US) ?: return false
        return mime.startsWith("image/") || mime.startsWith("video/")
    }

    @Suppress("DEPRECATION")
    private fun isExternalStoragePath(filePath: String): Boolean {
        val root = Environment.getExternalStorageDirectory().absolutePath
        return filePath.startsWith(root)
    }

    private fun resolveFileName(
        url: String,
        disposition: String?,
        contentType: String?,
    ): String {
        if (!disposition.isNullOrEmpty()) {
            val charset = Regex("(?i)\\bcharset=\\s*\"?([^\\s;\"]*)").find(disposition)
                ?.groupValues?.getOrNull(1)?.trim()?.uppercase(Locale.US)
            val star = Regex("(?i)\\bfilename\\*=([^']+)'([^']*)'\"?([^\"]+)\"?").find(disposition)
            val plain = Regex("(?i)\\bfilename=\"?([^\"]+)\"?").find(disposition)
            val raw = star?.groupValues?.getOrNull(3) ?: plain?.groupValues?.getOrNull(1)
            if (!raw.isNullOrEmpty()) {
                val decoded = try {
                    URLDecoder.decode(raw, charset ?: "UTF-8")
                } catch (_: Exception) {
                    raw
                }
                val single = decoded.substringAfterLast('/')
                if (single != "." && single != ".." && single.isNotEmpty()) {
                    return single
                }
            }
        }
        val segment = url.substringBefore('?').substringAfterLast('/')
        val decoded = try {
            URLDecoder.decode(segment, "UTF-8")
        } catch (_: Exception) {
            segment
        }
        val single = decoded.substringAfterLast('/')
        if (single == "." || single == "..") return ""
        return single.ifEmpty {
            val ext = contentType?.substringBefore(';')?.trim()?.substringAfter('/', "") ?: ""
            if (ext.isNotEmpty()) "download.$ext" else "download"
        }
    }

    companion object {
        const val WORK_TAG = "boorusphere_download"
        const val ARG_URL = "url"
        const val ARG_FILE_NAME = "file_name"
        const val ARG_SAVED_DIR = "saved_dir"
        const val ARG_IS_RESUME = "is_resume"
        const val ARG_SHOW_NOTIFICATION = "show_notification"
        const val ARG_OPEN_FILE_FROM_NOTIFICATION = "open_file_from_notification"

        private const val BUFFER_SIZE = 16 * 1024
        private const val CONNECT_TIMEOUT_MS = 15_000
        private const val READ_TIMEOUT_MS = 15_000
        private const val MAX_REDIRECTS = 5
        private const val PROGRESS_STEP = 5
        private const val DEFAULT_USER_AGENT = "Mozilla/5.0"
    }
}
