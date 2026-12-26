package io.chaldeaprjkt.boorusphere.downloader

import NativeDownloadStatus
import NativeDownloadTask
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.provider.BaseColumns
import org.json.JSONObject

data class DownloadTaskRecord(
    val primaryId: Int,
    val taskId: String,
    val url: String,
    val status: NativeDownloadStatus,
    val progress: Int,
    val fileName: String?,
    val savedDir: String,
    val headers: String,
    val mimeType: String?,
    val resumable: Boolean,
    val showNotification: Boolean,
    val openFileFromNotification: Boolean,
    val timeCreated: Long,
) {
    fun toPigeon(): NativeDownloadTask {
        return NativeDownloadTask(
            taskId = taskId,
            status = status,
            progress = progress.toLong(),
            url = url,
            fileName = fileName,
            savedDir = savedDir,
            timeCreated = timeCreated,
        )
    }

    fun parsedHeaders(): Map<String, String> {
        if (headers.isEmpty()) return emptyMap()
        return try {
            val json = JSONObject(headers)
            val map = mutableMapOf<String, String>()
            val keys = json.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                map[key] = json.optString(key, "")
            }
            map
        } catch (_: Exception) {
            emptyMap()
        }
    }
}

class DownloadTaskDbHelper private constructor(context: Context) :
    SQLiteOpenHelper(context, DATABASE_NAME, null, DATABASE_VERSION) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(SQL_CREATE_ENTRIES)
        createTaskIndexes(db)
    }

    private fun createTaskIndexes(db: SQLiteDatabase) {
        db.execSQL("CREATE INDEX IF NOT EXISTS task_by_id ON $TABLE_NAME ($COL_TASK_ID)")
        db.execSQL("CREATE INDEX IF NOT EXISTS task_by_status ON $TABLE_NAME ($COL_STATUS)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion <= 1) {
            db.execSQL(SQL_DELETE_ENTRIES)
            onCreate(db)
            return
        }
        if (oldVersion <= 2) {
            db.execSQL(
                "ALTER TABLE $TABLE_NAME ADD COLUMN $COL_SAVE_IN_PUBLIC_STORAGE TINYINT DEFAULT 0"
            )
        }
        if (oldVersion <= 3) {
            db.execSQL(
                "ALTER TABLE $TABLE_NAME ADD COLUMN $COL_ALLOW_CELLULAR TINYINT DEFAULT 1"
            )
        }
        if (oldVersion < 5) createTaskIndexes(db)
    }

    override fun onDowngrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        onUpgrade(db, oldVersion, newVersion)
    }

    companion object {
        const val DATABASE_NAME = "download_tasks.db"
        const val DATABASE_VERSION = 5
        const val TABLE_NAME = "task"

        const val COL_TASK_ID = "task_id"
        const val COL_URL = "url"
        const val COL_STATUS = "status"
        const val COL_PROGRESS = "progress"
        const val COL_FILE_NAME = "file_name"
        const val COL_SAVED_DIR = "saved_dir"
        const val COL_HEADERS = "headers"
        const val COL_MIME_TYPE = "mime_type"
        const val COL_RESUMABLE = "resumable"
        const val COL_SHOW_NOTIFICATION = "show_notification"
        const val COL_OPEN_FILE_FROM_NOTIFICATION = "open_file_from_notification"
        const val COL_TIME_CREATED = "time_created"
        const val COL_SAVE_IN_PUBLIC_STORAGE = "save_in_public_storage"
        const val COL_ALLOW_CELLULAR = "allow_cellular"

        private const val SQL_CREATE_ENTRIES =
            "CREATE TABLE $TABLE_NAME (" +
                "${BaseColumns._ID} INTEGER PRIMARY KEY," +
                "$COL_TASK_ID VARCHAR(256), " +
                "$COL_URL TEXT, " +
                "$COL_STATUS INTEGER DEFAULT 0, " +
                "$COL_PROGRESS INTEGER DEFAULT 0, " +
                "$COL_FILE_NAME TEXT, " +
                "$COL_SAVED_DIR TEXT, " +
                "$COL_HEADERS TEXT, " +
                "$COL_MIME_TYPE VARCHAR(128), " +
                "$COL_RESUMABLE TINYINT DEFAULT 0, " +
                "$COL_SHOW_NOTIFICATION TINYINT DEFAULT 0, " +
                "$COL_OPEN_FILE_FROM_NOTIFICATION TINYINT DEFAULT 0, " +
                "$COL_TIME_CREATED INTEGER DEFAULT 0, " +
                "$COL_SAVE_IN_PUBLIC_STORAGE TINYINT DEFAULT 0, " +
                "$COL_ALLOW_CELLULAR TINYINT DEFAULT 1" +
                ")"

        private const val SQL_DELETE_ENTRIES = "DROP TABLE IF EXISTS $TABLE_NAME"

        @Volatile
        private var instance: DownloadTaskDbHelper? = null

        fun getInstance(context: Context): DownloadTaskDbHelper {
            return instance ?: synchronized(this) {
                instance ?: DownloadTaskDbHelper(context.applicationContext).also {
                    instance = it
                }
            }
        }
    }
}

class DownloadTaskDao(private val dbHelper: DownloadTaskDbHelper) {

    @Synchronized
    fun insertTask(
        taskId: String,
        url: String,
        status: NativeDownloadStatus,
        progress: Int,
        fileName: String?,
        savedDir: String,
        headers: String,
        showNotification: Boolean,
        openFileFromNotification: Boolean,
    ): Int {
        val db = dbHelper.writableDatabase
        val values = ContentValues().apply {
            put(DownloadTaskDbHelper.COL_TASK_ID, taskId)
            put(DownloadTaskDbHelper.COL_URL, url)
            put(DownloadTaskDbHelper.COL_STATUS, status.raw)
            put(DownloadTaskDbHelper.COL_PROGRESS, progress)
            put(DownloadTaskDbHelper.COL_FILE_NAME, fileName)
            put(DownloadTaskDbHelper.COL_SAVED_DIR, savedDir)
            put(DownloadTaskDbHelper.COL_HEADERS, headers)
            put(DownloadTaskDbHelper.COL_MIME_TYPE, "unknown")
            put(DownloadTaskDbHelper.COL_RESUMABLE, 0)
            put(DownloadTaskDbHelper.COL_SHOW_NOTIFICATION, if (showNotification) 1 else 0)
            put(
                DownloadTaskDbHelper.COL_OPEN_FILE_FROM_NOTIFICATION,
                if (openFileFromNotification) 1 else 0
            )
            put(DownloadTaskDbHelper.COL_TIME_CREATED, System.currentTimeMillis())
            put(DownloadTaskDbHelper.COL_SAVE_IN_PUBLIC_STORAGE, 0)
            put(DownloadTaskDbHelper.COL_ALLOW_CELLULAR, 1)
        }
        var rowId = -1L
        db.beginTransaction()
        try {
            rowId = db.insertWithOnConflict(
                DownloadTaskDbHelper.TABLE_NAME,
                null,
                values,
                SQLiteDatabase.CONFLICT_REPLACE,
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return rowId.toInt()
    }

    @Synchronized
    fun loadAllTasks(): List<DownloadTaskRecord> = queryTasks(null, null)

    @Synchronized
    fun loadActiveTasks(): List<DownloadTaskRecord> = queryTasks(
        "${DownloadTaskDbHelper.COL_STATUS} IN (?, ?)",
        arrayOf(NativeDownloadStatus.RUNNING.raw.toString(), NativeDownloadStatus.ENQUEUED.raw.toString()),
    )

    @Synchronized
    fun loadTasksById(ids: List<String>): List<DownloadTaskRecord> =
        ids.distinct().chunked(500).flatMap { batch ->
            val placeholders = batch.joinToString(",") { "?" }
            queryTasks("${DownloadTaskDbHelper.COL_TASK_ID} IN ($placeholders)", batch.toTypedArray())
        }

    @Synchronized
    fun loadApkTasks(): List<DownloadTaskRecord> = queryTasks(
        "${DownloadTaskDbHelper.COL_FILE_NAME} LIKE ?",
        arrayOf("%.apk"),
    )

    private fun queryTasks(selection: String?, args: Array<String>?): List<DownloadTaskRecord> {
        val cursor = dbHelper.readableDatabase.query(
            DownloadTaskDbHelper.TABLE_NAME, null, selection, args, null, null, null,
        )
        val result = ArrayList<DownloadTaskRecord>()
        cursor.use {
            while (it.moveToNext()) result.add(parseCursor(it))
        }
        return result
    }

    @Synchronized
    fun loadTask(taskId: String): DownloadTaskRecord? {
        val db = dbHelper.readableDatabase
        val cursor = db.query(
            DownloadTaskDbHelper.TABLE_NAME,
            null,
            "${DownloadTaskDbHelper.COL_TASK_ID} = ?",
            arrayOf(taskId),
            null,
            null,
            null,
            "1",
        )
        cursor.use {
            if (it.moveToNext()) {
                return parseCursor(it)
            }
        }
        return null
    }

    @Synchronized
    fun updateStatusAndProgress(
        taskId: String,
        status: NativeDownloadStatus,
        progress: Int,
    ): Int {
        val db = dbHelper.writableDatabase
        val values = ContentValues().apply {
            put(DownloadTaskDbHelper.COL_STATUS, status.raw)
            put(DownloadTaskDbHelper.COL_PROGRESS, progress)
        }
        val (whereClause, whereArgs) = if (status == NativeDownloadStatus.CANCELED) {
            "${DownloadTaskDbHelper.COL_TASK_ID} = ?" to arrayOf(taskId)
        } else {
            "${DownloadTaskDbHelper.COL_TASK_ID} = ? AND ${DownloadTaskDbHelper.COL_STATUS} != ?" to
                arrayOf(taskId, NativeDownloadStatus.CANCELED.raw.toString())
        }
        var updated = 0
        db.beginTransaction()
        try {
            updated = db.update(
                DownloadTaskDbHelper.TABLE_NAME,
                values,
                whereClause,
                whereArgs,
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return updated
    }

    @Synchronized
    fun updateFileMetadata(taskId: String, fileName: String?, mimeType: String?) {
        val db = dbHelper.writableDatabase
        val values = ContentValues().apply {
            put(DownloadTaskDbHelper.COL_FILE_NAME, fileName)
            put(DownloadTaskDbHelper.COL_MIME_TYPE, mimeType)
        }
        db.beginTransaction()
        try {
            db.update(
                DownloadTaskDbHelper.TABLE_NAME,
                values,
                "${DownloadTaskDbHelper.COL_TASK_ID} = ?",
                arrayOf(taskId),
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    @Synchronized
    fun updateResumable(taskId: String, resumable: Boolean) {
        val db = dbHelper.writableDatabase
        val values = ContentValues().apply {
            put(DownloadTaskDbHelper.COL_RESUMABLE, if (resumable) 1 else 0)
        }
        db.beginTransaction()
        try {
            db.update(
                DownloadTaskDbHelper.TABLE_NAME,
                values,
                "${DownloadTaskDbHelper.COL_TASK_ID} = ?",
                arrayOf(taskId),
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    @Synchronized
    fun rekeyTask(
        currentTaskId: String,
        newTaskId: String,
        status: NativeDownloadStatus,
        progress: Int,
        resumable: Boolean,
    ) {
        val db = dbHelper.writableDatabase
        val values = ContentValues().apply {
            put(DownloadTaskDbHelper.COL_TASK_ID, newTaskId)
            put(DownloadTaskDbHelper.COL_STATUS, status.raw)
            put(DownloadTaskDbHelper.COL_PROGRESS, progress)
            put(DownloadTaskDbHelper.COL_RESUMABLE, if (resumable) 1 else 0)
        }
        db.beginTransaction()
        try {
            db.update(
                DownloadTaskDbHelper.TABLE_NAME,
                values,
                "${DownloadTaskDbHelper.COL_TASK_ID} = ?",
                arrayOf(currentTaskId),
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    @Synchronized
    fun deleteTask(taskId: String) {
        val db = dbHelper.writableDatabase
        db.beginTransaction()
        try {
            db.delete(
                DownloadTaskDbHelper.TABLE_NAME,
                "${DownloadTaskDbHelper.COL_TASK_ID} = ?",
                arrayOf(taskId),
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    private fun parseCursor(cursor: Cursor): DownloadTaskRecord {
        val primaryId = cursor.getInt(cursor.getColumnIndexOrThrow(BaseColumns._ID))
        val taskId = cursor.getString(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_TASK_ID))
        val rawStatus = cursor.getInt(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_STATUS))
        val progress = cursor.getInt(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_PROGRESS))
        val url = cursor.getString(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_URL))
        val fileName = cursor.getString(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_FILE_NAME))
        val savedDir = cursor.getString(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_SAVED_DIR))
        val headers = cursor.getString(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_HEADERS))
        val mimeType = cursor.getString(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_MIME_TYPE))
        val resumable = cursor.getInt(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_RESUMABLE))
        val showNotification =
            cursor.getInt(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_SHOW_NOTIFICATION))
        val openFromNotification =
            cursor.getInt(
                cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_OPEN_FILE_FROM_NOTIFICATION)
            )
        val timeCreated =
            cursor.getLong(cursor.getColumnIndexOrThrow(DownloadTaskDbHelper.COL_TIME_CREATED))

        return DownloadTaskRecord(
            primaryId = primaryId,
            taskId = taskId,
            url = url,
            status = NativeDownloadStatus.ofRaw(rawStatus) ?: NativeDownloadStatus.UNDEFINED,
            progress = progress,
            fileName = fileName,
            savedDir = savedDir,
            headers = headers ?: "",
            mimeType = mimeType,
            resumable = resumable == 1,
            showNotification = showNotification == 1,
            openFileFromNotification = openFromNotification == 1,
            timeCreated = timeCreated,
        )
    }
}
