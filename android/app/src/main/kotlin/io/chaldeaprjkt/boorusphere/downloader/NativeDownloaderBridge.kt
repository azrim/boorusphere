package io.chaldeaprjkt.boorusphere.downloader

import NativeDownloadStatus
import NativeDownloaderCallback
import android.os.Handler
import android.os.Looper

object NativeDownloaderBridge {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var callback: NativeDownloaderCallback? = null

    fun setCallback(callback: NativeDownloaderCallback?) {
        this.callback = callback
    }

    fun notifyProgress(taskId: String, status: NativeDownloadStatus, progress: Int) {
        mainHandler.post {
            callback?.onProgress(taskId, status, progress.toLong()) {}
        }
    }
}
