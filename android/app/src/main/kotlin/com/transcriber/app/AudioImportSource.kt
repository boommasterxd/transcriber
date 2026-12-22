package com.transcriber.app

import android.content.ContentResolver
import android.content.res.AssetFileDescriptor
import android.net.Uri
import android.os.CancellationSignal
import android.provider.OpenableColumns
import java.io.Closeable

/** Provider access can run locally in fixtures or behind the disposable process. */
internal interface AudioImportSource {
    fun metadata(uri: Uri, signal: CancellationSignal): AudioImportMetadata
    fun mimeType(uri: Uri): String?
    fun open(uri: Uri, signal: CancellationSignal): AudioImportHandle?
}

internal data class AudioImportMetadata(val name: String? = null, val size: Long? = null)

/** Keep quota length separate from pipe EOF so reliable errors cannot be hidden. */
internal class AudioImportHandle(
    private val descriptor: AssetFileDescriptor,
    private val knownLength: Long? = null,
) : Closeable {
    val length: Long get() = knownLength ?: descriptor.length
    fun createInputStream() = descriptor.createInputStream()
    override fun close() = descriptor.close()
}

internal class ResolverAudioImportSource(private val resolver: ContentResolver) : AudioImportSource {
    override fun metadata(uri: Uri, signal: CancellationSignal): AudioImportMetadata {
        if (uri.scheme.equals("file", ignoreCase = true)) return AudioImportMetadata()
        val projection = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return resolver.query(uri, projection, null, null, null, signal)?.use { cursor ->
            if (!cursor.moveToFirst()) return@use null
            val name = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME).takeIf { it >= 0 }
            val size = cursor.getColumnIndex(OpenableColumns.SIZE).takeIf { it >= 0 }
            AudioImportMetadata(name?.let(cursor::getString), size?.let(cursor::getString)?.toLongOrNull())
        } ?: AudioImportMetadata()
    }

    override fun mimeType(uri: Uri): String? = resolver.getType(uri)

    override fun open(uri: Uri, signal: CancellationSignal): AudioImportHandle? =
        resolver.openAssetFileDescriptor(uri, "r", signal)?.let { AudioImportHandle(it) }
}
