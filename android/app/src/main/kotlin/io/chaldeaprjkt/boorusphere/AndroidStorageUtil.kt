package io.chaldeaprjkt.boorusphere

import StorageUtil
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.os.Environment
import io.chaldeaprjkt.boorusphere.downloader.DownloadFileIntent


class AndroidStorageUtil(private val context: Context) : StorageUtil {
    override fun getStoragePath(): String {
        val file = Environment.getExternalStorageDirectory()
        return file.absolutePath
    }

    override fun scanMedia(path: String) {
        MediaScannerConnection.scanFile(context, arrayOf(path), null, null)
    }

    override fun getDownloadPath(): String {
        val file = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        return file.absolutePath
    }

    override fun open(filePath: String) {
        val intent = DownloadFileIntent.validatedFileIntent(context, filePath, null) ?: return
        context.startActivity(intent)
    }

    override fun shareText(text: String, subject: String?) {
        val sendIntent = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, text)
        if (subject != null) {
            sendIntent.putExtra(Intent.EXTRA_SUBJECT, subject)
        }

        val chooser = Intent.createChooser(sendIntent, null)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(chooser)
    }
}
