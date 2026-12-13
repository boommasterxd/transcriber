package com.transcriber.app

import android.media.MediaMetadataRetriever
import java.io.FileInputStream
import java.io.IOException
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

internal object AudioMetadataProbe {
    // Platform media I/O must not hold up cache cleanup. Allow a probe from
    // each active app entry point, with no pending work behind a stalled probe.
    private const val maximumWorkers = 2
    private const val idleSeconds = 10L
    private val worker = ThreadPoolExecutor(0, maximumWorkers, idleSeconds, TimeUnit.SECONDS, SynchronousQueue())

    fun readDuration(owner: AudioCacheQuota.Owner, path: String, reply: (Long?) -> Unit) {
        try {
            worker.execute { reply(durationMillis(owner, path)) }
        } catch (_: RejectedExecutionException) {
            reply(null)
        }
    }

    private fun durationMillis(owner: AudioCacheQuota.Owner, path: String): Long? = try {
        if (owner.owns(path)) readFileDuration(path) else null
    } catch (_: IOException) {
        null
    } catch (_: RuntimeException) {
        null
    }

    private fun readFileDuration(path: String): Long? {
        val retriever = MediaMetadataRetriever()
        try {
            FileInputStream(path).use { retriever.setDataSource(it.fd) }
            return retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.takeIf { it > 0 }
        } finally {
            retriever.release()
        }
    }
}
