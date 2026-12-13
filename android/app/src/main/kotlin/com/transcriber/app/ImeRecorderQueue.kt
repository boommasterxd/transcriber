package com.transcriber.app

import android.os.Handler
import android.os.Looper
import androidx.annotation.MainThread
import java.util.concurrent.Executor
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** Keeps dictation delivery on the UI thread and microphone transitions on a serial worker. */
@MainThread
internal class ImeRecorderQueue(
    private val recorder: PcmAudioRecorder,
    private val worker: Executor = hardwareWorker,
    private val main: Handler = Handler(Looper.getMainLooper()),
) {
    private var capture: PcmCaptureEvents? = null
    private var pendingChange: Any? = null
    private var needsStop = false

    fun start(sampleRate: Int, complete: (Boolean) -> Unit) = open(complete) { events ->
        recorder.start(sampleRate, events)
    }

    fun resume(complete: (Boolean) -> Unit) = open(complete, recorder::resume)

    fun pause(complete: (Boolean) -> Unit) {
        if (pendingChange != null || capture == null) {
            complete(false)
            return
        }
        cancelCapture()
        change(recorder::pause, complete)
    }

    fun stop(complete: ((Boolean) -> Unit)? = null) {
        cancelCapture()
        pendingChange = null
        if (!needsStop && complete == null) return
        needsStop = false
        runOnWorker({
            recorder.stop()
            true
        }, complete)
    }

    private fun open(complete: (Boolean) -> Unit, action: (PcmCaptureEvents) -> Boolean) {
        if (pendingChange != null || capture != null) {
            complete(false)
            return
        }
        // The publisher binds the capture to the editor on the UI thread.
        val events = recorder.openCapture()
        events.deferReads()
        capture = events
        needsStop = true
        change({ !events.isCancelled && action(events) }) { started ->
            if (!started && capture === events) cancelCapture()
            try {
                complete(started)
            } finally {
                // Preserve delivery order even when Android has audio ready immediately.
                events.allowReads()
            }
        }
    }

    private fun change(action: () -> Boolean, complete: (Boolean) -> Unit) {
        val request = Any()
        pendingChange = request
        runOnWorker(action) { changed ->
            val current = pendingChange === request
            if (current) pendingChange = null
            complete(current && changed)
        }
    }

    private fun cancelCapture() {
        capture?.cancel()
        capture = null
    }

    private fun runOnWorker(action: () -> Boolean, complete: ((Boolean) -> Unit)?) {
        worker.execute {
            val changed = try {
                action()
            } catch (_: RuntimeException) {
                false
            }
            if (complete != null) main.post { complete(changed) }
        }
    }

    private companion object {
        val hardwareWorker = ThreadPoolExecutor(0, 1, 15, TimeUnit.SECONDS, LinkedBlockingQueue()) {
            Thread(it, "transcriber-ime-audio-controls")
        }
    }
}
