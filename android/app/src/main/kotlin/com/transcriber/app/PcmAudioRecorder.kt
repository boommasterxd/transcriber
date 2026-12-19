package com.transcriber.app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** Streams bounded, in-memory PCM chunks. It never creates an audio file. */
class PcmAudioRecorder(
    private val context: Context,
    private val createCaptureEvents: () -> PcmCaptureEvents,
) {
    constructor(
        context: Context,
        onChunk: (ByteArray, Double) -> Unit,
        onFailure: (String) -> Unit,
    ) : this(
        context,
        {
            PcmCaptureEvents(
                offer = { bytes, level ->
                    onChunk(bytes, level)
                    true
                },
                fail = onFailure,
            )
        },
    )

    private val running = AtomicBoolean(false)
    private val generation = AtomicInteger(0)
    private var recorder: AudioRecord? = null
    private var worker: Thread? = null
    private var captureEvents: PcmCaptureEvents? = null
    private var configuredSampleRate: Int? = null
    private var paused = false

    fun hasPermission(): Boolean = context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
        PackageManager.PERMISSION_GRANTED

    @Synchronized
    fun start(sampleRate: Int, events: PcmCaptureEvents? = null): Boolean {
        if (running.get()) return false
        paused = false
        configuredSampleRate = sampleRate
        return startCapture(sampleRate, events)
    }

    @Synchronized
    fun pause(): Boolean {
        if (!running.get()) return false
        paused = true
        stopCapture()
        return true
    }

    @Synchronized
    fun resume(events: PcmCaptureEvents? = null): Boolean {
        val sampleRate = configuredSampleRate
        val resumed = if (paused && sampleRate != null) startCapture(sampleRate, events) else false
        if (resumed) paused = false
        return resumed
    }

    @Synchronized
    fun stop() {
        paused = false
        configuredSampleRate = null
        stopCapture()
    }

    internal fun openCapture(): PcmCaptureEvents = createCaptureEvents()

    private fun stopCapture() {
        val wasRunning = running.getAndSet(false)
        generation.incrementAndGet()
        captureEvents?.cancel()
        captureEvents = null
        if (!wasRunning) return
        val audioRecord = recorder
        val reader = worker
        worker = null
        recorder = null
        releaseAudioRecord(audioRecord, reader)
    }

    private fun startCapture(sampleRate: Int, prepared: PcmCaptureEvents?): Boolean {
        if (prepared?.isCancelled == true || !hasPermission() || !running.compareAndSet(false, true)) return false
        fun startReader(audioRecord: AudioRecord): Boolean {
            audioRecord.startRecording()
            if (prepared?.isCancelled == true) return false
            val events = prepared ?: openCapture()
            val captureGeneration = generation.incrementAndGet()
            captureEvents?.cancel()
            captureEvents = events
            recorder = audioRecord
            val reader = Thread({ readLoop(audioRecord, sampleRate, captureGeneration, events) }, workerName)
            worker = reader
            reader.start()
            return true
        }
        var audioRecord: AudioRecord? = null
        var started = false
        return try {
            audioRecord = createAudioRecord(sampleRate)
            started = audioRecord != null && audioRecord.state == AudioRecord.STATE_INITIALIZED &&
                prepared?.isCancelled != true && startReader(audioRecord)
            started
        } catch (_: RuntimeException) {
            false
        } finally {
            if (!started) {
                captureEvents?.cancel()
                captureEvents = null
                recorder = null
                worker = null
                running.set(false)
                releaseAudioRecord(audioRecord)
            }
        }
    }

    private fun readLoop(
        audioRecord: AudioRecord,
        sampleRate: Int,
        captureGeneration: Int,
        events: PcmCaptureEvents,
    ) {
        // Deliver the first 5 ms immediately. Batch subsequent reads in
        // 40 ms frames to bound stop latency without a 100 Hz UI event rate.
        val buffer = ByteArray(sampleRate / chunksPerSecond * BYTES_PER_SAMPLE)
        var requested = sampleRate / firstChunkDivisor * BYTES_PER_SAMPLE
        fun isCurrent(): Boolean = running.get() && generation.get() == captureGeneration && !events.isCancelled
        try {
            events.awaitStart()
            while (isCurrent()) {
                val count = audioRecord.read(buffer, 0, requested, AudioRecord.READ_BLOCKING)
                if (!isCurrent() || !events.dispatchRead(buffer, count)) break
                if (count > 0) requested = buffer.size
            }
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        } catch (_: IllegalStateException) {
            if (isCurrent()) {
                events.fail("audio_read_failed")
            }
        } finally {
            releaseCompletedCapture(audioRecord, captureGeneration, events)
        }
    }

    @Synchronized
    private fun releaseCompletedCapture(
        audioRecord: AudioRecord,
        captureGeneration: Int,
        events: PcmCaptureEvents,
    ) {
        // A cancelled reader leaves the device for the queued pause or stop to release.
        if (events.isCancelled) return
        if (!generation.compareAndSet(captureGeneration, captureGeneration + 1)) return
        running.set(false)
        recorder = null
        worker = null
        releaseAudioRecord(audioRecord)
    }

    private companion object {
        const val firstChunkDivisor = 200
        const val chunksPerSecond = 25
        const val workerName = "transcriber-pcm-recorder"
    }
}

private const val BUFFER_SLICES_PER_SECOND = 5
private const val BYTES_PER_SAMPLE = 2

private fun createAudioRecord(sampleRate: Int): AudioRecord? {
    val minimum = AudioRecord.getMinBufferSize(
        sampleRate,
        AudioFormat.CHANNEL_IN_MONO,
        AudioFormat.ENCODING_PCM_16BIT,
    )
    if (minimum <= 0) return null
    return AudioRecord(
        MediaRecorder.AudioSource.VOICE_RECOGNITION,
        sampleRate,
        AudioFormat.CHANNEL_IN_MONO,
        AudioFormat.ENCODING_PCM_16BIT,
        maxOf(minimum, sampleRate / BUFFER_SLICES_PER_SECOND * BYTES_PER_SAMPLE),
    )
}

private fun releaseAudioRecord(audioRecord: AudioRecord?, reader: Thread? = null) {
    try {
        audioRecord?.stop()
    } catch (_: IllegalStateException) {
        // Capture may have failed before Android entered recording state.
    } finally {
        reader?.interrupt()
        audioRecord?.release()
    }
}

class PcmCaptureEvents(
    val offer: (ByteArray, Double) -> Boolean,
    val fail: (String) -> Unit,
    cancel: () -> Unit = {},
) {
    private val cancelDelivery = cancel
    private val cancelled = AtomicBoolean(false)
    private var startGate: CountDownLatch? = null

    internal val isCancelled: Boolean get() = cancelled.get()

    fun cancel() {
        if (cancelled.compareAndSet(false, true)) {
            try {
                cancelDelivery()
            } finally {
                allowReads()
            }
        }
    }

    internal fun deferReads() {
        startGate = CountDownLatch(1)
    }

    internal fun allowReads() {
        startGate?.countDown()
    }

    internal fun awaitStart() {
        startGate?.await()
    }

    internal fun dispatchRead(buffer: ByteArray, count: Int): Boolean = when {
        count < 0 -> {
            fail("audio_read_failed")
            false
        }
        count > 0 -> {
            val chunk = buffer.copyOf(count)
            offer(chunk, PcmLevelMeter.normalizedLevel(chunk))
        }
        else -> true
    }
}
