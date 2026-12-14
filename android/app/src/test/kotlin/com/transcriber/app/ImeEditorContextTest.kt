package com.transcriber.app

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
    fun invalidationClearsOnlyTrackedCompositionOnOriginalConnection() {
        val service = mock(TranscriberInputMethodService::class.java)
        val original = mock(InputConnection::class.java)
        val next = mock(InputConnection::class.java)
        val editor = ImeEditorContext(service)
        `when`(original.setComposingText("speech", 1)).thenReturn(true)
        `when`(original.setComposingText("", 1)).thenReturn(true)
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
        assertTrue(editor.setComposition(connection, "speech"))
        editor.updateSelection(0, 5, -1, -1)
        editor.start(null)
        assertTrue(editor.setComposition(connection, "speech"))
        assertTrue(editor.commitComposition(connection, "complete"))
        editor.invalidate()
        verify(connection, never()).setComposingText("", 1)
    }
}
