package com.transcriber.app

import android.text.InputType
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentCaptor
import org.mockito.Mockito.any
import org.mockito.Mockito.mock
import org.mockito.Mockito.times
import org.mockito.Mockito.verify
import org.mockito.Mockito.verifyNoInteractions
import org.mockito.Mockito.verifyNoMoreInteractions
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class ImeMethodHandlerTest {
    @Test
    fun deletionUsesOnlySelectionOffsetsOrHostKeyEvents() {
        val service = mock(TranscriberInputMethodService::class.java)
        val editor = ImeEditorContext(service)
        val transport = NativeChannelHarness()
        val connection = mock(InputConnection::class.java)
        val info = EditorInfo().apply {
            inputType = InputType.TYPE_CLASS_TEXT
            initialSelStart = 7
            initialSelEnd = 3
        }
        `when`(service.currentInputEditorInfo).thenReturn(info)
        `when`(service.currentInputConnection).thenReturn(connection)
        `when`(connection.commitText("", 1)).thenReturn(true)
        `when`(connection.deleteSurroundingTextInCodePoints(1, 0)).thenReturn(true)
        `when`(connection.sendKeyEvent(any(KeyEvent::class.java))).thenReturn(true)
        ImeMethodHandler(service, transport, editor, mock(PcmAudioRecorder::class.java)).register { null }
        editor.start(info)
        editor.visible = true
        val arguments = mapOf("sessionId" to editor.sessionId)

        assertEquals(1, transport.call("app/keyboard/ime", "deleteBackward", arguments))
        verify(connection).commitText("", 1)

        editor.updateSelection(3, 3, -1, -1)
        assertEquals(1, transport.call("app/keyboard/ime", "deleteBackward", arguments))
        verify(connection).deleteSurroundingTextInCodePoints(1, 0)

        assertEquals(1, transport.call("app/keyboard/ime", "deleteBackward", arguments))
        val events = ArgumentCaptor.forClass(KeyEvent::class.java)
        verify(connection, times(2)).sendKeyEvent(events.capture())
        assertEquals(
            listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP),
            events.allValues.map { it.action },
        )
        assertEquals(listOf(KeyEvent.KEYCODE_DEL, KeyEvent.KEYCODE_DEL), events.allValues.map { it.keyCode })
        verifyNoMoreInteractions(connection)
    }

    @Test
    fun lateCommitFromPreviousEditorCannotWriteIntoNewEditor() {
        val service = mock(TranscriberInputMethodService::class.java)
        val recorder = mock(PcmAudioRecorder::class.java)
        val editor = ImeEditorContext(service)
        val transport = NativeChannelHarness()
        val info = EditorInfo().apply {
            inputType = InputType.TYPE_CLASS_TEXT
            initialSelStart = 0
            initialSelEnd = 0
        }
        val original = mock(InputConnection::class.java)
        val next = mock(InputConnection::class.java)
        `when`(service.currentInputEditorInfo).thenReturn(info)
        `when`(service.currentInputConnection).thenReturn(original)
        `when`(original.finishComposingText()).thenReturn(true)
        `when`(original.commitText("First transcript", 1)).thenReturn(true)
        val view = View(RuntimeEnvironment.getApplication())
        val handler = ImeMethodHandler(service, transport, editor, recorder)
        handler.register { view }
        editor.start(info)
        editor.visible = true
        val first = mapOf("sessionId" to editor.sessionId, "text" to "First transcript")

        fun keepOn() = transport.call("app/keyboard/ime", "keepScreenOn", first + ("enabled" to true))
        keepOn()
        assertEquals(true, view.keepScreenOn)
        assertEquals(true, transport.call("app/keyboard/ime", "commitText", first))
        verify(original).commitText("First transcript", 1)

        handler.stopCapture()
        assertEquals(false, view.keepScreenOn)
        `when`(service.currentInputConnection).thenReturn(next)
        editor.start(info)
        keepOn()
        assertEquals(false, view.keepScreenOn)
        assertEquals(false, transport.call("app/keyboard/ime", "commitText", first))
        assertEquals(0, transport.call("app/keyboard/ime", "deleteBackward", first))
        verifyNoInteractions(next)
    }
}
