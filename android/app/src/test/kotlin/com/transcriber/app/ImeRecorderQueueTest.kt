package com.transcriber.app

import android.os.Looper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.inOrder
import org.mockito.Mockito.mock
import org.mockito.Mockito.verifyNoMoreInteractions
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.Executor

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class ImeRecorderQueueTest {
    private val recorder = mock(PcmAudioRecorder::class.java)
    private val hardware = ArrayDeque<Runnable>()
    private val queue = ImeRecorderQueue(recorder, Executor { hardware.addLast(it) })

    @Test
    fun endingTheEditorRevokesDeliveryBeforeHardwareCleanupAndOrdersTheNextStart() {
        val previous = captureEvents()
        val next = captureEvents()
        `when`(recorder.openCapture()).thenReturn(previous, next)
        `when`(recorder.start(16_000, previous)).thenReturn(true)
        `when`(recorder.start(24_000, next)).thenReturn(true)
        val replies = mutableListOf<String>()
        val recordingOrder = inOrder(recorder)

        queue.start(16_000) { replies.add("previous:$it") }
        recordingOrder.verify(recorder).openCapture()
        verifyNoMoreInteractions(recorder)
        hardware.removeFirst().run()
        recordingOrder.verify(recorder).start(16_000, previous)

        queue.stop { replies.add("stop:$it") }
        assertTrue(previous.isCancelled)
        assertFalse(previous.offer(byteArrayOf(1, 0), 0.1))
        verifyNoMoreInteractions(recorder)

        queue.start(24_000) { replies.add("next:$it") }
        recordingOrder.verify(recorder).openCapture()
        hardware.removeFirst().run()
        hardware.removeFirst().run()
        recordingOrder.verify(recorder).stop()
        recordingOrder.verify(recorder).start(24_000, next)
        assertTrue(replies.isEmpty())
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(listOf("previous:false", "stop:true", "next:true"), replies)
        assertFalse(next.isCancelled)
    }

    @Test
    fun releasingBeforeStartRunsSkipsOpeningTheMicrophone() {
        val pending = captureEvents()
        `when`(recorder.openCapture()).thenReturn(pending)
        val replies = mutableListOf<Boolean>()

        queue.start(16_000, replies::add)
        queue.stop()
        queue.stop()
        assertTrue(pending.isCancelled)
        assertEquals(2, hardware.size)
        while (hardware.isNotEmpty()) hardware.removeFirst().run()
        shadowOf(Looper.getMainLooper()).idle()

        val recordingOrder = inOrder(recorder)
        recordingOrder.verify(recorder).openCapture()
        recordingOrder.verify(recorder).stop()
        verifyNoMoreInteractions(recorder)
        assertEquals(listOf(false), replies)
    }

    private fun captureEvents(): PcmCaptureEvents {
        var delivering = true
        return PcmCaptureEvents(
            offer = { _, _ -> delivering },
            fail = { error(it) },
            cancel = { delivering = false },
        )
    }
}
