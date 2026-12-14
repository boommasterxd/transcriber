package com.transcriber.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** A user-initiated download outlives the Flutter engine. This service never opens the installer. */
class UpdateDownloadService : Service() {
    private val notifications by lazy { getSystemService(NotificationManager::class.java) }
    private var running: UpdateJob? = null
    private val main = Handler(Looper.getMainLooper())
    private val deadline = Runnable { running?.interrupt() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val job = active
        if (job == null) {
            stopSelf(startId)
        } else if (running == null) {
            running = job
            try {
                val label = getString(R.string.update_channel)
                notifications.createNotificationChannel(
                    NotificationChannel(channel, label, NotificationManager.IMPORTANCE_LOW),
                )
                startForeground(notificationId, notification(job))
                main.postDelayed(deadline, downloadLimitMs)
                worker.execute { execute(job, startId) }
            } catch (_: RuntimeException) {
                finish(job, startId, "blocked")
            }
        }
        return START_NOT_STICKY
    }

    private fun execute(job: UpdateJob, startId: Int) {
        val failure = job.execute(applicationContext) {
            if (job.percent % notificationStep == 0 && !job.cancelled) {
                runCatching { notifications.notify(notificationId, notification(job)) }
            }
        }
        main.post { finish(job, startId, failure) }
    }

    private fun notification(job: UpdateJob): Notification = Notification.Builder(this, channel)
        .setContentTitle(getString(R.string.update_downloading, job.target.version))
        .setContentText(if (job.percent == 0) null else getString(R.string.update_progress, job.percent))
        .setCategory(Notification.CATEGORY_PROGRESS)
        .setShowWhen(false)
        .setSmallIcon(android.R.drawable.stat_sys_download)
        .setOnlyAlertOnce(true)
        .setOngoing(true)
        .setProgress(FULL_PROGRESS, job.percent, job.percent == 0)
        .build()

    private fun finish(job: UpdateJob, startId: Int, failure: String?) {
        if (active !== job) return
        main.removeCallbacks(deadline)
        running = null
        lastError = failure?.takeUnless { job.cancelled }?.let { job.target to it }
        active = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf(startId)
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        running?.interrupt()
        stopSelf(startId)
    }

    override fun onDestroy() {
        main.removeCallbacks(deadline)
        running?.interrupt()
        super.onDestroy()
    }

    companion object {
        private const val channel = "updates"
        private const val notificationId = 801
        private const val notificationStep = 5
        private val downloadLimitMs = TimeUnit.MINUTES.toMillis(5)
        private val worker = Executors.newSingleThreadExecutor()

        @Volatile
        private var active: UpdateJob? = null

        @Volatile
        private var lastError: Pair<UpdateTarget, String>? = null

        /** Called on the main thread. A second engine can only attach to the same transfer. */
        internal fun start(context: Context, target: UpdateTarget) {
            val current = active
            if (current != null) {
                val previous = current.target
                check(previous.version == target.version && previous.bytes == target.bytes)
                check(previous.digest == target.digest && !current.cancelled)
                return
            }
            lastError = null
            active = UpdateJob(target)
            var started = false
            try {
                checkNotNull(context.startForegroundService(Intent(context, UpdateDownloadService::class.java)))
                started = true
            } finally {
                if (!started) active = null
            }
        }

        internal fun prune(context: Context) {
            worker.execute { runCatching { UpdateCache(context.cacheDir).prune() } }
        }

        /** Serialize cache access, including cancellation after a rename, with the writer. */
        internal fun status(context: Context, cancel: Boolean, respond: (Result<Map<String, Any?>?>) -> Unit) {
            val current = active
            if (cancel) {
                lastError = null
                current?.cancelled = true
                current?.interrupt()
            } else if (current != null && !current.cancelled) {
                respond(Result.success(current.target.snapshot("downloading", current.percent)))
                return
            }
            worker.execute {
                respond(
                    runCatching {
                        val cache = UpdateCache(context.cacheDir)
                        if (cancel) cache.prune(null)
                        snapshot(cache)
                    },
                )
            }
        }

        private fun snapshot(cache: UpdateCache): Map<String, Any?>? {
            val saved = cache.snapshot()
            val (target, error) = lastError ?: return saved
            val same = saved?.get("version") == target.version && saved["bytes"] == target.bytes &&
                (target.digest == null || saved["hash"] == target.digest)
            val snapshot = if (same) requireNotNull(saved) else target.snapshot("failed", 0)
            return snapshot + ("error" to error)
        }
    }
}

private class UpdateJob(val target: UpdateTarget) {
    private val source = ReleaseAssets(target.version)

    @Volatile
    private var transfer: UpdateTransfer? = null

    @Volatile
    var cancelled = false

    @Volatile
    var percent = 0

    fun interrupt() {
        transfer?.interrupted = true
        Thread { source.interrupt() }.start()
    }

    fun execute(context: Context, changed: () -> Unit): String? {
        return try {
            if (!UpdateArchive.supported(context)) return "invalid"
            val cache = UpdateCache(context.cacheDir)
            val operation = UpdateTransfer(cache, source, target) { next ->
                if (next != percent) {
                    percent = next
                    changed()
                }
            }
            transfer = operation
            if (!cancelled) operation.run()
            null
        } catch (error: TransferFailure) {
            error.code.takeUnless { cancelled }
        } catch (_: IllegalArgumentException) {
            "invalid"
        } catch (_: Exception) {
            if (cancelled) null else "network"
        }
    }
}
