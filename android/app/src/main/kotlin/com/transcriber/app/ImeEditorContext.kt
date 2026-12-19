package com.transcriber.app

import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection

/** Guards access to the current InputConnection with a rotating editor session. */
class ImeEditorContext(
    private val service: TranscriberInputMethodService,
) : DictationEditor {
    private val gate = EditorSessionGate()
    private var startedField: Field? = null
    private var connectionAtStart: InputConnection? = null
    var visible = false
        set(value) {
            field = value
            gate.setVisible(value)
        }

    private var composition: Pair<InputConnection, Int>? = null
    private var compositionConfirmed = false
    private var draft: String? = null

    private var safeSelection = false
    internal var hasSelection: Boolean? = null
    private var anchor = -1
    private val pendingLengths = ArrayDeque<Int>()

    override val sessionId: String
        get() = gate.sessionId

    override val canInsert: Boolean
        get() = safeSelection && composition == null

    internal val deletionConnection: InputConnection?
        get() = service.currentInputConnection?.takeIf { it === connectionAtStart }

    fun start(editorInfo: EditorInfo?) {
        clearComposition()
        startedField = editorInfo?.identity()
        connectionAtStart = service.currentInputConnection
        safeSelection = EditorFieldPolicy.hasCaret(editorInfo)
        hasSelection = selectionAt(editorInfo?.initialSelStart ?: -1, editorInfo?.initialSelEnd ?: -1)
        anchor = editorInfo?.initialSelStart ?: -1
        pendingLengths.clear()
        gate.startEditor(EditorFieldPolicy.isSupported(editorInfo))
    }

    // Android can restart input in the same editor while the microphone opens.
    // Never carry a composing range across a restart: EditorInfo has no span ID.
    fun refresh(info: EditorInfo?): Boolean {
        val current = info?.identity() ?: return false
        val connection = service.currentInputConnection
        val unchanged = current == startedField && info.initialSelStart == anchor
        val attached = connection != null && (connection === connectionAtStart || current.hasStableId)
        val eligible = gate.accepts(sessionId) && canInsert && EditorFieldPolicy.isSupported(info)
        val keep = eligible && unchanged && attached && EditorFieldPolicy.hasCaret(info)
        if (keep) connectionAtStart = connection
        return keep
    }

    override fun invalidate() {
        clearComposition()
        safeSelection = false
        hasSelection = null
        visible = false
        connectionAtStart = null
        startedField = null
        gate.invalidate()
    }

    override fun write(text: String, composing: Boolean): Boolean {
        val connection = service.currentInputConnection ?: return false
        hasSelection = null
        return when {
            !safeSelection -> false
            composition == null && text.isEmpty() -> true
            // A previous keyboard or take may have left a composing span.
            // Close it in place before starting our own range at the caret.
            composition == null && !connection.finishComposingText() -> false
            composing -> setComposition(connection, text)
            else -> commitComposition(connection, text)
        }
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
            compositionConfirmed = false
            pendingLengths.clear()
            anchor = -1
        }
        return changed
    }

    override fun clearComposition(): Boolean {
        draft = null
        val (connection) = composition ?: return false
        hasSelection = null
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
        hasSelection = if (composition == null && candidatesStart < 0 && candidatesEnd < 0) {
            selectionAt(selectionStart, selectionEnd)
        } else {
            null
        }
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

private fun selectionAt(start: Int, end: Int): Boolean? =
    if (start >= 0 && end >= 0) start != end else null

private fun Pair<InputConnection, Int>?.belongsTo(connection: InputConnection): Boolean =
    this == null || first === connection

// Snapshot scalar metadata only. EditorInfo itself can contain surrounding text.
private data class Field(val owner: String?, val id: Int, val name: String?, val type: Int) {
    val hasStableId: Boolean get() = !owner.isNullOrBlank() && id > 0
}

private fun EditorInfo.identity() = Field(packageName, fieldId, fieldName, inputType)
