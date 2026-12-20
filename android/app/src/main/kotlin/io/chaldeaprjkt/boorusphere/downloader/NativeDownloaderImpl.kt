package io.chaldeaprjkt.boorusphere.downloader

import DownloadNotificationRequest
import EnqueueDownloadRequest
import NativeDownloadStatus
import NativeDownloadTask
import NativeDownloader
import NativeDownloaderException
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.provider.MediaStore
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.Data
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkInfo
import androidx.work.WorkManager
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.TimeUnit

class NativeDownloaderImpl(context: Context) : NativeDownloader {
    private val appContext: Context = context.applicationContext
    private val dbHelper: DownloadTaskDbHelper by lazy {
        DownloadTaskDbHelper.getInstance(appContext)
    }
    private val taskDao: DownloadTaskDao by lazy {
        DownloadTaskDao(dbHelper)
    }

    override fun initialize() {
        DownloadNotificationHelper.ensureChannel(appContext)
        // Touch the database once so schema migrations run at boot.
        dbHelper.readableDatabase
        reconcileStaleTasks()
    }

    private fun reconcileStaleTasks() {
        val stale = taskDao.loadAllTasks().filter {
            it.status == NativeDownloadStatus.RUNNING ||
                it.status == NativeDownloadStatus.ENQUEUED
        }
        if (stale.isEmpty()) return
        // One query for every download, on the platform thread that answers
        // this call: a wait per task would stack up for a queued batch. A
        // query that does not answer in time leaves the rows as they are for
        // the next start instead of reading every task as lost.
        val workStates = runCatching {
            WorkManager.getInstance(appContext)
                .getWorkInfosByTag(DownloadWorker.WORK_TAG)
                .get(RECONCILE_TIMEOUT_MS, TimeUnit.MILLISECONDS)
                .associate { it.id.toString() to it.state }
        }.getOrNull() ?: return
        for (task in stale) {
            val workState = workStates[task.taskId]
            when {
                task.status == NativeDownloadStatus.RUNNING &&
                    workState == WorkInfo.State.ENQUEUED -> {
                    taskDao.updateStatusAndProgress(
                        task.taskId,
                        NativeDownloadStatus.ENQUEUED,
                        task.progress,
                    )
                }

                workState == WorkInfo.State.CANCELLED -> {
                    val nextStatus = if (task.resumable) {
                        NativeDownloadStatus.PAUSED
                    } else {
                        NativeDownloadStatus.CANCELED
                    }
                    taskDao.updateStatusAndProgress(task.taskId, nextStatus, task.progress)
                }

                workState == WorkInfo.State.FAILED || workState == null -> {
                    taskDao.updateStatusAndProgress(
                        task.taskId,
                        NativeDownloadStatus.FAILED,
                        task.progress,
                    )
                }
            }
        }
    }

    private fun workStateOf(taskId: String): WorkInfo.State? {
        return runCatching {
            WorkManager.getInstance(appContext)
                .getWorkInfoById(UUID.fromString(taskId))
                .get(500L, TimeUnit.MILLISECONDS)
                ?.state
        }.getOrNull()
    }

    override fun enqueue(request: EnqueueDownloadRequest): String? {
        val workRequest = buildWorkRequest(
            url = request.url,
            savedDir = request.savedDir,
            fileName = request.fileName,
            isResume = false,
            showNotification = request.showNotification,
            openFileFromNotification = request.openFileFromNotification,
        )
        val taskId = workRequest.id.toString()
        val headersJson = JSONObject(request.headers).toString()

        val primaryId = taskDao.insertTask(
            taskId = taskId,
            url = request.url,
            status = NativeDownloadStatus.ENQUEUED,
            progress = 0,
            fileName = request.fileName,
            savedDir = request.savedDir,
            headers = headersJson,
            showNotification = request.showNotification,
            openFileFromNotification = request.openFileFromNotification,
        )
        if (request.showNotification && primaryId > 0) {
            DownloadNotificationHelper.ensureChannel(appContext)
            DownloadNotificationHelper.notify(
                context = appContext,
                primaryId = primaryId,
                title = request.fileName.ifEmpty { request.url },
                status = NativeDownloadStatus.ENQUEUED,
                progress = 0,
                intent = null,
                finalize = false,
            )
        }
        WorkManager.getInstance(appContext).enqueue(workRequest)
        return taskId
    }

    override fun loadTasks(): List<NativeDownloadTask> {
        return taskDao.loadAllTasks().map { it.toPigeon() }
    }

    override fun loadApkTasks(): List<NativeDownloadTask> {
        return taskDao.loadApkTasks().map { it.toPigeon() }
    }

    override fun cancel(taskId: String) {
        val task = taskDao.loadTask(taskId)
        if (task != null && task.status != NativeDownloadStatus.COMPLETE) {
            val activeWorker = workStateOf(taskId) == WorkInfo.State.RUNNING
            taskDao.updateResumable(taskId, false)
            taskDao.updateStatusAndProgress(taskId, NativeDownloadStatus.CANCELED, task.progress)
            runCatching {
                WorkManager.getInstance(appContext).cancelWorkById(UUID.fromString(taskId))
            }
            if (!activeWorker ||
                task.status == NativeDownloadStatus.ENQUEUED ||
                task.status == NativeDownloadStatus.PAUSED
            ) {
                if (task.showNotification) {
                    DownloadNotificationHelper.ensureChannel(appContext)
                    DownloadNotificationHelper.notify(
                        context = appContext,
                        primaryId = task.primaryId,
                        title = task.fileName ?: task.url,
                        status = NativeDownloadStatus.CANCELED,
                        progress = task.progress,
                        intent = null,
                        finalize = true,
                    )
                }
                NativeDownloaderBridge.notifyProgress(
                    taskId,
                    NativeDownloadStatus.CANCELED,
                    task.progress,
                )
            }
            return
        }
        runCatching {
            WorkManager.getInstance(appContext).cancelWorkById(UUID.fromString(taskId))
        }
    }

    override fun pause(taskId: String) {
        val task = taskDao.loadTask(taskId) ?: return
        if (task.status == NativeDownloadStatus.COMPLETE ||
            task.status == NativeDownloadStatus.FAILED ||
            task.status == NativeDownloadStatus.CANCELED
        ) {
            return
        }
        val activeWorker = workStateOf(taskId) == WorkInfo.State.RUNNING
        taskDao.updateResumable(taskId, true)
        runCatching {
            WorkManager.getInstance(appContext).cancelWorkById(UUID.fromString(taskId))
        }
        if (task.status == NativeDownloadStatus.ENQUEUED || !activeWorker) {
            taskDao.updateStatusAndProgress(taskId, NativeDownloadStatus.PAUSED, task.progress)
            if (task.showNotification) {
                DownloadNotificationHelper.ensureChannel(appContext)
                DownloadNotificationHelper.notify(
                    context = appContext,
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

    override fun resume(taskId: String): String? {
        val task = taskDao.loadTask(taskId)
            ?: throw NativeDownloaderException("invalid_task_id", "Task $taskId not found")
        if (task.status != NativeDownloadStatus.PAUSED) {
            throw NativeDownloaderException("invalid_status", "Only paused tasks can be resumed")
        }
        val fileName = resolveStoredFileName(task)
        val partialFile = File(task.savedDir, fileName)
        if (!partialFile.exists()) {
            taskDao.updateResumable(taskId, false)
            throw NativeDownloaderException("invalid_data", "Partial file missing for $taskId")
        }

        val workRequest = buildWorkRequest(
            url = task.url,
            savedDir = task.savedDir,
            fileName = fileName,
            isResume = true,
            showNotification = task.showNotification,
            openFileFromNotification = task.openFileFromNotification,
        )
        val newTaskId = workRequest.id.toString()
        taskDao.rekeyTask(
            currentTaskId = taskId,
            newTaskId = newTaskId,
            status = NativeDownloadStatus.ENQUEUED,
            progress = task.progress,
            resumable = false,
        )
        if (task.showNotification) {
            DownloadNotificationHelper.ensureChannel(appContext)
            DownloadNotificationHelper.notify(
                context = appContext,
                primaryId = task.primaryId,
                title = fileName.ifEmpty { task.url },
                status = NativeDownloadStatus.ENQUEUED,
                progress = task.progress,
                intent = null,
                finalize = false,
            )
        }
        NativeDownloaderBridge.notifyProgress(
            newTaskId,
            NativeDownloadStatus.ENQUEUED,
            task.progress,
        )
        WorkManager.getInstance(appContext).enqueue(workRequest)
        return newTaskId
    }

    override fun retry(taskId: String): String? {
        val task = taskDao.loadTask(taskId)
            ?: throw NativeDownloaderException("invalid_task_id", "Task $taskId not found")
        if (task.status != NativeDownloadStatus.FAILED &&
            task.status != NativeDownloadStatus.CANCELED
        ) {
            throw NativeDownloaderException(
                "invalid_status",
                "Only failed and canceled tasks can be retried",
            )
        }

        val fileName = resolveStoredFileName(task)
        val workRequest = buildWorkRequest(
            url = task.url,
            savedDir = task.savedDir,
            fileName = fileName,
            isResume = false,
            showNotification = task.showNotification,
            openFileFromNotification = task.openFileFromNotification,
        )
        val newTaskId = workRequest.id.toString()
        taskDao.rekeyTask(
            currentTaskId = taskId,
            newTaskId = newTaskId,
            status = NativeDownloadStatus.ENQUEUED,
            progress = 0,
            resumable = false,
        )
        if (task.showNotification) {
            DownloadNotificationHelper.ensureChannel(appContext)
            DownloadNotificationHelper.notify(
                context = appContext,
                primaryId = task.primaryId,
                title = fileName.ifEmpty { task.url },
                status = NativeDownloadStatus.ENQUEUED,
                progress = 0,
                intent = null,
                finalize = false,
            )
        }
        NativeDownloaderBridge.notifyProgress(
            newTaskId,
            NativeDownloadStatus.ENQUEUED,
            0,
        )
        WorkManager.getInstance(appContext).enqueue(workRequest)
        return newTaskId
    }

    override fun remove(taskId: String, shouldDeleteContent: Boolean) {
        val task = taskDao.loadTask(taskId) ?: return
        if (task.status == NativeDownloadStatus.ENQUEUED ||
            task.status == NativeDownloadStatus.RUNNING
        ) {
            runCatching {
                WorkManager.getInstance(appContext).cancelWorkById(UUID.fromString(taskId))
            }
        }
        if (shouldDeleteContent) {
            val file = File(task.savedDir, resolveStoredFileName(task))
            if (file.exists()) {
                runCatching { deleteInMediaStore(file) }
                file.delete()
            }
        }
        taskDao.deleteTask(taskId)
        DownloadNotificationHelper.cancel(appContext, task.primaryId)
    }

    override fun open(taskId: String): Boolean {
        val task = taskDao.loadTask(taskId)
            ?: throw NativeDownloaderException("invalid_task_id", "Task $taskId not found")
        if (task.status != NativeDownloadStatus.COMPLETE) {
            throw NativeDownloaderException("invalid_status", "Only completed tasks can be opened")
        }
        val filePath = File(task.savedDir, resolveStoredFileName(task)).absolutePath
        val intent = DownloadFileIntent.validatedFileIntent(appContext, filePath, task.mimeType)
            ?: return false
        appContext.startActivity(intent)
        return true
    }

    override fun showNotification(request: DownloadNotificationRequest) {
        DownloadNotificationHelper.ensureChannel(appContext)
        val task = taskDao.loadTask(request.id)
        val notificationId = task?.primaryId ?: DownloadNotificationHelper.syntheticIdFor(request.id)
        val intent = if (request.status == NativeDownloadStatus.COMPLETE &&
            !request.filePath.isNullOrEmpty()
        ) {
            DownloadNotificationHelper.buildOpenPendingIntent(
                context = appContext,
                notificationId = notificationId,
                filePath = request.filePath,
                contentType = task?.mimeType,
            )
        } else {
            null
        }
        val finalize = request.status == NativeDownloadStatus.COMPLETE ||
            request.status == NativeDownloadStatus.FAILED ||
            request.status == NativeDownloadStatus.CANCELED ||
            request.status == NativeDownloadStatus.PAUSED
        DownloadNotificationHelper.notify(
            context = appContext,
            primaryId = notificationId,
            title = request.title,
            status = request.status,
            progress = request.progress.toInt(),
            intent = intent,
            finalize = finalize,
            subtitle = request.subtitle,
        )
    }

    private fun resolveStoredFileName(task: DownloadTaskRecord): String {
        val stored = task.fileName
        if (!stored.isNullOrEmpty()) return stored
        return task.url.substringBefore('?').substringAfterLast('/')
    }

    private fun buildWorkRequest(
        url: String,
        savedDir: String,
        fileName: String,
        isResume: Boolean,
        showNotification: Boolean,
        openFileFromNotification: Boolean,
    ): OneTimeWorkRequest {
        val data = Data.Builder()
            .putString(DownloadWorker.ARG_URL, url)
            .putString(DownloadWorker.ARG_SAVED_DIR, savedDir)
            .putString(DownloadWorker.ARG_FILE_NAME, fileName)
            .putBoolean(DownloadWorker.ARG_IS_RESUME, isResume)
            .putBoolean(DownloadWorker.ARG_SHOW_NOTIFICATION, showNotification)
            .putBoolean(DownloadWorker.ARG_OPEN_FILE_FROM_NOTIFICATION, openFileFromNotification)
            .build()

        val constraints = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()

        return OneTimeWorkRequestBuilder<DownloadWorker>()
            .setConstraints(constraints)
            .addTag(DownloadWorker.WORK_TAG)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 10L, TimeUnit.SECONDS)
            .setInputData(data)
            .build()
    }

    @Suppress("DEPRECATION")
    private fun deleteInMediaStore(file: File) {
        val resolver: ContentResolver = appContext.contentResolver
        val selectionArgs = arrayOf(file.absolutePath)

        val imageProjection = arrayOf(MediaStore.Images.Media._ID)
        resolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            imageProjection,
            "${MediaStore.Images.Media.DATA} = ?",
            selectionArgs,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getLong(cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID))
                val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
                resolver.delete(uri, null, null)
            }
        }

        val videoProjection = arrayOf(MediaStore.Video.Media._ID)
        resolver.query(
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
            videoProjection,
            "${MediaStore.Video.Media.DATA} = ?",
            selectionArgs,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getLong(cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID))
                val uri = ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id)
                resolver.delete(uri, null, null)
            }
        }
    }

    private companion object {
        const val RECONCILE_TIMEOUT_MS = 1_000L
    }
}
