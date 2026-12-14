package com.transcriber.app

import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection

/** Guards access to the current InputConnection with a rotating editor session. */
class ImeEditorContext(
    private val service: TranscriberInputMethodService,
) : DictationEditor {
    private val gate = EditorSessionGate()
    private var visible = false
    private var composition: Pair<InputConnection, Int>? = null
    private var compositionConfirmed = false
    private var draft: String? = null

    private var safeSelection = true
    private var anchor = -1
    private val pendingLengths = ArrayDeque<Int>()

    override val sessionId: String
        get() = gate.sessionId

    fun start(editorInfo: EditorInfo?) {
        clearComposition()
        safeSelection = editorInfo?.initialSelStart == editorInfo?.initialSelEnd
        anchor = editorInfo?.initialSelStart ?: -1
        pendingLengths.clear()
        gate.startEditor(EditorFieldPolicy.isSupported(editorInfo))
    }

    fun setVisible(isVisible: Boolean) {
        visible = isVisible
        gate.setVisible(isVisible)
    }

    override fun invalidate() {
        clearComposition()
        visible = false
        gate.invalidate()
    }

    override fun write(text: String, composing: Boolean): Boolean {
        val connection = service.currentInputConnection ?: return false
        return if (composing) setComposition(connection, text) else commitComposition(connection, text)
    }

    fun setComposition(connection: InputConnection, text: String): Boolean {
        if (!safeSelection || !composition.belongsTo(connection)) return false
        val changed = connection.setComposingText(text, 1)
        if (changed) {
            composition = if (text.isEmpty()) null else connection to text.length
            draft = text.takeIf { it.isNotEmpty() }
            if (pendingLengths.size == MAX_PENDING) pendingLengths.removeFirst()
            pendingLengths.addLast(text.length)
            compositionConfirmed = false
        }
        return changed
    }

    fun commitComposition(connection: InputConnection, text: String): Boolean {
        if (!safeSelection || !composition.belongsTo(connection)) return false
        // The host may have already finalized our last composing update.
        // Finishing it in place cannot append a duplicate of the same words.
        val changed = if (draft == text) connection.finishComposingText() else connection.commitText(text, 1)
        if (changed) {
            draft = null
            composition = null
            pendingLengths.clear()
            anchor = -1
        }
        return changed
    }

    override fun clearComposition(): Boolean {
        draft = null
        val (connection) = composition ?: return false
        composition = null
        pendingLengths.clear()
        anchor = -1
        val confirmed = compositionConfirmed
        compositionConfirmed = false
        val cleared = confirmed && connection.setComposingText("", 1)
        if (cleared) connection.finishComposingText()
        return cleared
    }

    fun updateSelection(selectionStart: Int, selectionEnd: Int, candidatesStart: Int, candidatesEnd: Int) {
        val collapsed = selectionStart >= 0 && selectionStart == selectionEnd
        val expected = composition?.second
        if (expected == null) {
            safeSelection = collapsed && candidatesStart < 0 && candidatesEnd < 0
            anchor = selectionStart
            return
        }
        // Android may acknowledge several drafts at once. A moved cursor,
        // unrelated span or lost composition must never become our edit target.
        val length = candidatesEnd - candidatesStart
        if (anchor < 0) anchor = candidatesStart
        safeSelection = safeSelection && collapsed && candidatesStart >= 0 &&
            candidatesStart == anchor && selectionEnd == candidatesEnd &&
            (length == expected || length in pendingLengths)
        compositionConfirmed = safeSelection && length == expected
        if (compositionConfirmed) pendingLengths.clear()
    }

    private companion object {
        const val MAX_PENDING = 32
    }

    override fun accepts(candidate: String?): Boolean =
        visible && gate.accepts(candidate) && EditorFieldPolicy.isSupported(service.currentInputEditorInfo)

    override fun state(microphoneGranted: Boolean): Map<String, Any> {
        val supported = gate.accepts(gate.sessionId) &&
            EditorFieldPolicy.isSupported(service.currentInputEditorInfo)
        return mapOf(
            "sessionId" to gate.sessionId,
            "visible" to visible,
            "supported" to supported,
            "microphoneGranted" to microphoneGranted,
        )
    }
}

private fun Pair<InputConnection, Int>?.belongsTo(connection: InputConnection): Boolean =
    this == null || first === connection
