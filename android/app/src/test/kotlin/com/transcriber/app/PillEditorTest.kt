package com.transcriber.app

import android.accessibilityservice.InputMethod
import android.app.KeyguardManager
import android.provider.Settings
import android.text.InputType
import android.view.inputmethod.EditorInfo
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.verifyNoInteractions
import org.mockito.Mockito.verifyNoMoreInteractions
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class PillEditorTest {
    private val service = mock(DictationPillService::class.java)
    private val method = mock(InputMethod::class.java)
    private val connection = mock(PillWriter::class.java)
    private val textField = EditorInfo().apply {
        inputType = InputType.TYPE_CLASS_TEXT
        imeOptions = EditorInfo.IME_ACTION_SEARCH or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        initialSelStart = 0
        initialSelEnd = 0
    }
    private val context = RuntimeEnvironment.getApplication()
    private val editor = PillEditor(service) { connection }

    private fun start() {
        val keyguard = mock(KeyguardManager::class.java)
        `when`(service.getSystemService(KeyguardManager::class.java)).thenReturn(keyguard)
        `when`(service.contentResolver).thenReturn(context.contentResolver)
        `when`(service.packageName).thenReturn(context.packageName)
        `when`(service.inputMethod).thenReturn(method)
        `when`(method.currentInputStarted).thenReturn(true)
        `when`(method.currentInputEditorInfo).thenReturn(textField)
        Settings.Secure.putString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD, "other/.Keyboard")
        assertTrue(editor.begin(textField))
        editor.show()
    }

    @Test
    fun onlyFinalTextIsWrittenAndTheHostTextIsNeverRead() {
        start()
        assertTrue(editor.write("interim", composing = true))
        assertTrue(editor.clearComposition())
        verifyNoInteractions(connection)
        assertTrue(editor.write("dictated", composing = false))
        verify(connection).insert("dictated")
        assertTrue(editor.write("draft", composing = true))
        assertTrue(editor.write(" text", composing = false))
        verify(connection).insert(" text")
        verifyNoMoreInteractions(connection)
    }

    @Test
    fun invalidatedAndSensitiveFieldsRejectEvenLateResults() {
        start()
        val previous = editor.sessionId
        editor.invalidate()
        assertFalse(editor.write("late", composing = false))
        editor.show()
        assertFalse(editor.accepts(previous))
        textField.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
        assertFalse(editor.write("private", composing = false))
        assertFalse(editor.begin(textField))
        verifyNoInteractions(connection)
    }

    @Test
    fun onlyTheSelectionAtStartMayBeReplacedAndOnlyOnce() {
        textField.initialSelStart = -1
        textField.initialSelEnd = -1
        start()
        assertFalse(editor.canInsert)
        assertFalse(editor.write("unknown", composing = false))
        editor.updateSelection(2, 8, -1, -1)
        assertFalse(editor.write("late", composing = false))
        assertTrue(editor.canInsert)
        editor.bindSelection()
        assertTrue(editor.write("draft", composing = true))
        editor.updateSelection(2, 6, -1, -1)
        editor.updateSelection(2, 8, -1, -1)
        assertFalse(editor.write("changed", composing = false))
        editor.bindSelection()
        editor.updateSelection(8, 8, 4, 8)
        assertFalse(editor.write("late", composing = false))
        verifyNoInteractions(connection)
        editor.updateSelection(8, 2, -1, -1)
        editor.bindSelection()
        assertFalse(editor.write("interrupted", composing = false, recovery = true))
        verifyNoInteractions(connection)
        editor.bindSelection()
        assertTrue(editor.write("final", composing = false))
        assertFalse(editor.write("duplicate", composing = false))
        verify(connection).insert("final")
        verifyNoMoreInteractions(connection)
    }

    @Test
    fun selectingTheFullKeyboardSuppressesThePill() {
        start()
        val keyboard = android.content.ComponentName(context, TranscriberInputMethodService::class.java)
        Settings.Secure.putString(
            context.contentResolver,
            Settings.Secure.DEFAULT_INPUT_METHOD,
            keyboard.flattenToShortString(),
        )
        assertFalse(editor.begin(textField))
        assertFalse(editor.write("late", composing = false))
        verifyNoInteractions(connection)
    }
}
