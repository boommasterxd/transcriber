package com.transcriber.app

import android.text.InputType
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.widget.EditText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.never
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class ImeEditorContextTest {
    @Test
    fun replacingASelectionKeepsOriginalTextUntilOneFinalCommit() {
        val service = mock(TranscriberInputMethodService::class.java)
        val field = EditText(RuntimeEnvironment.getApplication()).apply {
            setText("ab123cd")
            setSelection(5, 2)
        }
        val info = EditorInfo()
        val connection = checkNotNull(field.onCreateInputConnection(info))
        `when`(service.currentInputEditorInfo).thenReturn(info)
        `when`(service.currentInputConnection).thenReturn(connection)
        val editor = ImeEditorContext(service)
        editor.start(info)
        editor.visible = true
        assertTrue(editor.canInsert)
        editor.bindSelection()
        assertTrue(editor.write("partial", composing = true))
        assertTrue(editor.write("revision", composing = true))
        editor.clearComposition()
        assertEquals("ab123cd", field.text.toString())
        assertEquals(5, field.selectionStart)
        assertEquals(2, field.selectionEnd)
        editor.bindSelection()
        assertFalse(editor.write("incomplete", composing = false, recovery = true))
        assertEquals("ab123cd", field.text.toString())
        editor.bindSelection()
        editor.updateSelection(5, 3, -1, -1)
        editor.updateSelection(5, 2, -1, -1)
        assertFalse(editor.write("late", composing = false))
        editor.bindSelection()
        assertTrue(editor.write("final", composing = false))
        assertFalse(editor.write("duplicate", composing = false))
        assertEquals("abfinalcd", field.text.toString())
        assertEquals(7, field.selectionStart)
        assertEquals(7, field.selectionEnd)
    }

    @Test
    fun tappingInsideAndOutsideTheDraftKeepsOneInsertionAndAllowsTheNextTake() {
        val service = mock(TranscriberInputMethodService::class.java)
        val editor = ImeEditorContext(service)
        val field = EditText(RuntimeEnvironment.getApplication()).apply {
            setText("before  after")
            setSelection(7)
        }
        val info = EditorInfo()
        val connection = checkNotNull(field.onCreateInputConnection(info))
        `when`(service.currentInputEditorInfo).thenReturn(info)
        `when`(service.currentInputConnection).thenReturn(connection)
        editor.start(info)
        editor.visible = true
        val session = editor.sessionId
        fun reportSelection() {
            editor.updateSelection(
                field.selectionStart,
                field.selectionEnd,
                BaseInputConnection.getComposingSpanStart(field.text),
                BaseInputConnection.getComposingSpanEnd(field.text),
            )
        }
        assertTrue(editor.write("one", composing = true))
        reportSelection()
        field.setSelection(8)
        reportSelection()
        assertTrue(editor.write("one two", composing = true))
        reportSelection()
        field.setSelection(2)
        reportSelection()
        assertTrue(editor.write("one two", composing = false))
        assertEquals("before one two after", field.text.toString())
        assertEquals(14, field.selectionStart)
        reportSelection()
        assertTrue(editor.accepts(session) && editor.canInsert)
        assertTrue(editor.write(" three", composing = false))
        assertEquals("before one two three after", field.text.toString())
    }

    @Test
    fun aLostDraftRejectsLateEditsButReleasesTheCaretOnCleanup() {
        val service = mock(TranscriberInputMethodService::class.java)
        val connection = mock(InputConnection::class.java)
        val editor = ImeEditorContext(service)
        `when`(service.currentInputConnection).thenReturn(connection)
        `when`(connection.setComposingText("draft", 1)).thenReturn(true)
        `when`(connection.finishComposingText()).thenReturn(true)
        `when`(connection.commitText("new", 1)).thenReturn(true)
        val info = EditorInfo().apply {
            initialSelStart = 5
            initialSelEnd = 5
            inputType = InputType.TYPE_CLASS_TEXT
        }
        editor.start(info)
        assertTrue(editor.write("draft", composing = true))
        editor.updateSelection(10, 10, 5, 10)
        editor.updateSelection(3, 3, -1, -1)
        assertFalse(editor.write("late", composing = false))
        assertFalse(editor.clearComposition())
        verify(connection, never()).commitText("late", 1)
        verify(connection, never()).setComposingText("", 1)
        assertTrue(editor.canInsert)
        assertTrue(editor.write("new", composing = false))
    }

    @Test
    fun aTapReportedForThePreviousRevisionDoesNotInvalidateTheNextOne() {
        val editor = ImeEditorContext(mock(TranscriberInputMethodService::class.java))
        val connection = mock(InputConnection::class.java)
        `when`(connection.setComposingText("one", 1)).thenReturn(true)
        `when`(connection.setComposingText("one two", 1)).thenReturn(true)
        `when`(connection.setComposingText("", 1)).thenReturn(true)
        editor.updateSelection(4, 4, -1, -1)
        assertTrue(editor.setComposition(connection, "one"))
        editor.updateSelection(7, 7, 4, 7)
        assertTrue(editor.setComposition(connection, "one two"))
        editor.updateSelection(5, 5, 4, 7)
        assertEquals(null, editor.confirmedCaret)
        editor.updateSelection(7, 7, 4, 11)
        assertTrue(editor.clearComposition())
        verify(connection).setComposingText("", 1)
        verify(connection).finishComposingText()
    }

    @Test
    fun aSelectionInTheDraftOrAnUncertainCommitCannotEraseText() {
        val editor = ImeEditorContext(mock(TranscriberInputMethodService::class.java))
        val connection = mock(InputConnection::class.java)
        `when`(connection.setComposingText("draft", 1)).thenReturn(true)
        editor.updateSelection(3, 3, -1, -1)
        assertTrue(editor.setComposition(connection, "draft"))
        editor.updateSelection(4, 7, 3, 8)
        editor.updateSelection(7, 7, 3, 8)
        assertFalse(editor.commitComposition(connection, "late"))
        verify(connection, never()).commitText("late", 1)
        assertFalse(editor.clearComposition())
        editor.updateSelection(9, 9, -1, -1)
        assertTrue(editor.setComposition(connection, "draft"))
        editor.updateSelection(12, 12, 9, 14)
        assertFalse(editor.commitComposition(connection, "final"))
        verify(connection).commitText("final", 1)
        assertFalse(editor.clearComposition())
        verify(connection, never()).setComposingText("", 1)
        assertTrue(editor.canInsert)
    }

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
