package io.chaldeaprjkt.boorusphere.downloader

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileInputStream
import java.net.URLConnection
import java.util.Locale

object DownloadFileIntent {

    private fun buildIntent(context: Context, file: File, mime: String?): Intent {
        val intent = Intent(Intent.ACTION_VIEW)
        val uri: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                file,
            )
        } else {
            Uri.fromFile(file)
        }
        intent.setDataAndType(uri, mime)
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION
        return intent
    }

    @Synchronized
    fun validatedFileIntent(context: Context, path: String, contentType: String?): Intent? {
        val file = File(path)
        if (!file.exists()) return null

        val normalizedType = contentType?.substringBefore(';')?.trim()?.lowercase(Locale.US)
            ?.takeIf { it.isNotEmpty() && it != "unknown" && it != "application/octet-stream" }

        val candidates = linkedSetOf<String?>()
        if (file.extension.equals("apk", ignoreCase = true)) {
            candidates.add("application/vnd.android.package-archive")
        }
        if (normalizedType != null) {
            candidates.add(normalizedType)
        }
        val ext = file.extension.lowercase(Locale.US)
        if (ext.isNotEmpty()) {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)?.let { candidates.add(it) }
        }
        try {
            FileInputStream(file).use { input ->
                URLConnection.guessContentTypeFromStream(input)?.let { candidates.add(it) }
            }
        } catch (_: Exception) {
        }
        URLConnection.guessContentTypeFromName(path)?.let { candidates.add(it) }
        candidates.add(null)

        for (mime in candidates) {
            val intent = try {
                buildIntent(context, file, mime)
            } catch (_: IllegalArgumentException) {
                return null
            }
            if (canBeHandled(context, intent)) {
                return intent
            }
        }
        return null
    }

    private fun canBeHandled(context: Context, intent: Intent): Boolean {
        return context.packageManager.queryIntentActivities(intent, 0).isNotEmpty()
    }
}
