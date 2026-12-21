package com.transcriber.app

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.annotation.RequiresApi
import java.io.File

internal class UpdateExport(
    private val resolver: ContentResolver,
    private val archive: UpdateArchive,
    private val file: File,
) {
    fun save(document: Uri?): String {
        if (document != null) {
            copy(document)
            return displayName(document)
        }
        check(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
        return publish()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun publish(): String {
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, filename(archive))
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val downloads = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = checkNotNull(resolver.insert(downloads, values))
        var published = false
        try {
            copy(uri)
            val name = displayName(uri)
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1)
            published = true
            return name
        } finally {
            if (!published) runCatching { resolver.delete(uri, null, null) }
        }
    }

    private fun copy(uri: Uri) {
        checkNotNull(resolver.openOutputStream(uri, "wt")).use { archive.verifyStream(file, it) }
    }

    private fun displayName(uri: Uri): String {
        val columns = arrayOf(OpenableColumns.DISPLAY_NAME)
        return resolver.query(uri, columns, null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0)?.take(MAX_NAME) else null
        } ?: filename(archive)
    }

    companion object {
        private const val MAX_NAME = 255
        private const val mime = "application/vnd.android.package-archive"

        private fun filename(archive: UpdateArchive): String {
            val edition = if (BuildConfig.STANDARD_EDITION) "Standard" else "Full"
            return "Transcriber-${archive.version}-$edition.apk"
        }

        fun picker(archive: UpdateArchive): Intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime)
            .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
            .putExtra(Intent.EXTRA_TITLE, filename(archive))
    }
}
