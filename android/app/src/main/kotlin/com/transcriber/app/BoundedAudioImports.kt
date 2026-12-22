package com.transcriber.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

internal object BoundedAudioImports {
    private const val importDeadlineMillis = 60_000L

    // Foreign calls run in a disposable service; this slot only handles local I/O.
    private val importWorker = ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(1))
    private val cleanupWorker = ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(1))

    fun createControl() = ShareImportControl(cleanupWorker)

    fun canRead(context: Context, uri: Uri): Boolean =
        hasDocumentGrant(context, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)

    fun copy(
        context: Context,
        uri: Uri,
        mimeType: String?,
        owner: AudioCacheQuota.Owner,
        control: ShareImportControl,
    ): String? {
        val source = RemoteAudioImportSource(context)
        control.onCancel(source::close)
        try {
            source.connect()
            return ShareAudioCache(context.cacheDir, source, owner) {}.copy(uri, mimeType, control)
        } finally {
            source.close()
            source.awaitShutdown()
        }
    }

    fun createCoordinator(control: ShareImportControl): ShareImportCoordinator {
        val main = Handler(Looper.getMainLooper())
        return ShareImportCoordinator(
            importWorker,
            { main.post(it) },
            { expire ->
                val deadline = Runnable(expire)
                main.postDelayed(deadline, importDeadlineMillis)
                val cancel: () -> Unit = { main.removeCallbacks(deadline) }
                cancel
            },
            control,
        )
    }
}
