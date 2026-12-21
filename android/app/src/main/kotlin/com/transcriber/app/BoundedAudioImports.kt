package com.transcriber.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

internal object BoundedAudioImports {
    private const val importDeadlineMillis = 60_000L

    // A provider ignoring cancellation occupies the single process-wide import slot.
    private val importWorker = ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS, SynchronousQueue())
    private val cleanupWorker = ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(1))

    fun createControl() = ShareImportControl(cleanupWorker)

    fun canRead(context: Context, uri: Uri): Boolean =
        hasDocumentGrant(context, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)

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
