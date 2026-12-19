package com.transcriber.app

import android.text.InputType
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.never
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class ImeEditorContextTest {
    @Test
    fun restartKeepsOnlyTheSameSafeCaretBeforeAnyDraft() {
        val service = mock(TranscriberInputMethodService::class.java)
        val editor = ImeEditorContext(service)
        val connection = mock(InputConnection::class.java)
        val info = EditorInfo().apply {
            packageName = "example.app"
            fieldId = 42
            initialSelStart = 3
            initialSelEnd = 3
            inputType = InputType.TYPE_CLASS_TEXT
            imeOptions = EditorInfo.IME_ACTION_SEARCH or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        }
        `when`(service.currentInputEditorInfo).thenReturn(info)
        `when`(service.currentInputConnection).thenReturn(mock(InputConnection::class.java))
        editor.start(info)
        editor.visible = true
        val session = editor.sessionId
        `when`(service.currentInputConnection).thenReturn(connection)
        assertTrue(editor.refresh(info))
        assertTrue(editor.refresh(info))
        assertTrue(editor.accepts(session))
        info.fieldId++
        assertFalse(editor.refresh(info))
        info.fieldId--
        info.initialSelEnd++
        assertFalse(editor.refresh(info))
        info.initialSelEnd--
        info.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
        assertFalse(editor.refresh(info))
        info.inputType = InputType.TYPE_CLASS_TEXT
        `when`(connection.setComposingText("draft", 1)).thenReturn(true)
        assertTrue(editor.setComposition(connection, "draft"))
        assertFalse(editor.refresh(info))
        editor.invalidate()
        assertFalse(editor.refresh(info))
        assertFalse(editor.accepts(session))
    }

    @Test
    fun anonymousFieldCannotTransferCaptureToAnotherConnection() {
        val service = mock(TranscriberInputMethodService::class.java)
        val editor = ImeEditorContext(service)
        val info = EditorInfo().apply {
            inputType = InputType.TYPE_CLASS_TEXT
            initialSelStart = 0
            initialSelEnd = 0
        }
        `when`(service.currentInputConnection).thenReturn(mock(InputConnection::class.java))
        editor.start(info)
        editor.visible = true
        assertTrue(editor.refresh(info))
        `when`(service.currentInputConnection).thenReturn(mock(InputConnection::class.java))
        assertFalse(editor.refresh(info))
    }

    @Test
    fun invalidationClearsOnlyTrackedCompositionOnOriginalConnection() {
        val service = mock(TranscriberInputMethodService::class.java)
        val original = mock(InputConnection::class.java)
        val next = mock(InputConnection::class.java)
        val editor = ImeEditorContext(service)
        `when`(original.setComposingText("speech", 1)).thenReturn(true)
        `when`(original.setComposingText("", 1)).thenReturn(true)
        editor.updateSelection(7, 7, -1, -1)
        assertTrue(editor.setComposition(original, "speech"))
        editor.updateSelection(13, 13, 7, 13)
        `when`(service.currentInputConnection).thenReturn(next)
        editor.invalidate()
        verify(original).setComposingText("", 1)
        verify(original).finishComposingText()
        verify(next, never()).setComposingText("", 1)
    }

    @Test
    fun identicalFinalOnlyEndsTheComposingRange() {
        val editor = ImeEditorContext(mock(TranscriberInputMethodService::class.java))
        val connection = mock(InputConnection::class.java)
        `when`(connection.setComposingText("last", 1)).thenReturn(true)
        `when`(connection.finishComposingText()).thenReturn(true)
        editor.updateSelection(5, 5, -1, -1)
        assertTrue(editor.setComposition(connection, "last"))
        editor.updateSelection(9, 9, 5, 9)
        assertTrue(editor.commitComposition(connection, "last"))
        verify(connection).finishComposingText()
        verify(connection, never()).commitText("last", 1)
    }

    @Test
    fun foreignSelectionOrReplacedCompositionBlocksLateWrites() {
        val editor = ImeEditorContext(mock(TranscriberInputMethodService::class.java))
        val connection = mock(InputConnection::class.java)
        editor.updateSelection(1, 5, -1, -1)
        assertFalse(editor.setComposition(connection, "draft"))
        editor.updateSelection(5, 5, -1, -1)
        `when`(connection.setComposingText("draft", 1)).thenReturn(true)
        assertTrue(editor.setComposition(connection, "draft"))
        editor.updateSelection(10, 10, 5, 10)
        assertFalse(editor.commitComposition(mock(InputConnection::class.java), "late"))
        editor.updateSelection(12, 12, 7, 12)
        assertFalse(editor.commitComposition(connection, "late"))
        assertFalse(editor.clearComposition())
        verify(connection, never()).commitText("late", 1)
    }

    @Test
    fun missingOrChangedSpanAndCommittedTextAreNeverCleared() {
        val service = mock(TranscriberInputMethodService::class.java)
        val connection = mock(InputConnection::class.java)
        val editor = ImeEditorContext(service)
        `when`(connection.setComposingText("speech", 1)).thenReturn(true)
        `when`(connection.commitText("complete", 1)).thenReturn(true)
        editor.updateSelection(0, 0, -1, -1)
        assertTrue(editor.setComposition(connection, "speech"))
        editor.updateSelection(0, 5, -1, -1)
        editor.start(null)
        assertFalse(editor.setComposition(connection, "speech"))
        editor.updateSelection(0, 0, -1, -1)
        assertTrue(editor.setComposition(connection, "speech"))
        assertTrue(editor.commitComposition(connection, "complete"))
        editor.invalidate()
        verify(connection, never()).setComposingText("", 1)
    }
}
