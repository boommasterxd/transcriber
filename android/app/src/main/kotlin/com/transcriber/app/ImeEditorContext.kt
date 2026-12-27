package com.transcriber.app

import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection

/** Guards access to the current InputConnection with a rotating editor session. */
class ImeEditorContext(
    private val service: TranscriberInputMethodService,
) : DictationEditor() {
    private val gate = EditorSessionGate()
    private var startedField: Field? = null
    private var connectionAtStart: InputConnection? = null
    var visible = false
        set(value) {
            field = value
            gate.setVisible(value)
        }

    private var draft: ImeDraft? = null
    internal val confirmedCaret: Int? get() = draft?.confirmedCaret
    private val canWrite: Boolean get() = draft?.intact ?: selection.writable
    private val canCompose: Boolean get() = !selection.replacing && canWrite
    internal var hasSelection: Boolean? = null

    override val sessionId: String
        get() = gate.sessionId

    override val canInsert: Boolean
        get() = super.canInsert && draft == null

    internal val activeConnection: InputConnection?
        get() = service.currentInputConnection?.takeIf { it === connectionAtStart }

    fun start(editorInfo: EditorInfo?) {
        clearComposition()
        startedField = editorInfo?.identity()
        connectionAtStart = service.currentInputConnection
        selection.reset(editorInfo)
        hasSelection = selection.selected
        gate.startEditor(EditorFieldPolicy.isSupported(editorInfo))
    }

    // Android can restart input in the same editor while the microphone opens.
    // Never carry a composing range across a restart: EditorInfo has no span ID.
    fun refresh(info: EditorInfo?): Boolean {
        val current = info?.identity() ?: return false
        val connection = service.currentInputConnection
        val unchanged = current == startedField && selection.matches(info)
        val attached = connection != null &&
            (connection === connectionAtStart || current.hasStableId && !selection.replacing)
        val eligible = gate.accepts(sessionId) && canInsert && EditorFieldPolicy.isSupported(info)
        val keep = eligible && unchanged && attached
        if (keep) connectionAtStart = connection
        return keep
    }

    override fun invalidate() {
        clearComposition()
        selection.reset(null)
        hasSelection = null
        visible = false
        connectionAtStart = null
        startedField = null
        gate.invalidate()
    }

    override fun write(text: String, composing: Boolean, recovery: Boolean): Boolean {
        val connection = activeConnection ?: return false
        val replacing = selection.replacing
        if (!replacing || !composing) hasSelection = null
        return when {
            !canWrite -> false
            // Composing would immediately delete the selection. Leave it
            // untouched for all revisions, cancellation and recovery.
            replacing && composing -> true
            replacing -> selection.acceptFinal(text, recovery) && connection.replaceSelection(text)
            draft == null && text.isEmpty() -> true
            // A previous keyboard or take may have left a composing span.
            // Close it in place before starting our own range at the caret.
            draft == null && !connection.finishComposingText() -> false
            composing -> setComposition(connection, text)
            else -> commitComposition(connection, text)
        }
    }

    fun setComposition(connection: InputConnection, text: String): Boolean {
        val current = draft ?: ImeDraft(connection, selection.caret)
        if (!canCompose || current.connection !== connection) return false
        val changed = current.replace(text)
        if (changed) draft = current.takeIf { text.isNotEmpty() }
        return changed
    }

    fun commitComposition(connection: InputConnection, text: String): Boolean {
        val current = draft
        if (!canCompose || current != null && current.connection !== connection) return false
        // A final write consumes ownership even if the host declines it.
        // Cleanup must never delete text after an uncertain delivery.
        draft = null
        selection.afterComposition()
        return current?.commit(text) ?: connection.commitText(text, 1)
    }

    override fun clearComposition(): Boolean {
        val current = draft ?: return false
        val confirmed = confirmedCaret != null
        draft = null
        hasSelection = null
        if (current.intact) selection.afterComposition()
        val cleared = confirmed && current.connection.setComposingText("", 1)
        if (cleared) current.connection.finishComposingText()
        return cleared
    }

    fun updateSelection(selectionStart: Int, selectionEnd: Int, candidatesStart: Int, candidatesEnd: Int) {
        val composing = candidatesStart >= 0 || candidatesEnd >= 0
        selection.update(selectionStart, selectionEnd, composing)
        hasSelection = selection.selected.takeIf { draft == null }
        val caret = selectionStart.takeIf { it >= 0 && it == selectionEnd }
        draft?.observe(caret, candidatesStart, candidatesEnd)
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

private fun InputConnection.replaceSelection(text: String): Boolean =
    finishComposingText() && commitText(text, 1)

/** Owns exactly one composing span. A lost span stays lost for this take. */
private class ImeDraft(val connection: InputConnection, private var start: Int) {
    private val pendingLengths = ArrayDeque<Int>()
    private var text = ""
    var intact = true
        private set
    var confirmedCaret: Int? = null
        private set

    fun replace(next: String): Boolean {
        if (!connection.setComposingText(next, 1)) return false
        // A tap on the previous revision can arrive before its replacement
        // is acknowledged. Only the newest length permits deleting the span.
        if (text.isNotEmpty() && text.length != next.length) {
            if (pendingLengths.size == MAX_PENDING) pendingLengths.removeFirst()
            pendingLengths.addLast(text.length)
        }
        text = next
        confirmedCaret = null
        return true
    }

    fun observe(caret: Int?, from: Int, to: Int) {
        // A cursor can be inside or outside the range without changing it.
        if (start < 0 && caret == to) start = from
        val length = to - from
        intact = intact && caret != null && from >= 0 && from == start &&
            (length == text.length || length in pendingLengths)
        confirmedCaret = caret.takeIf { intact && length == text.length }
        if (confirmedCaret != null) pendingLengths.clear()
    }

    fun commit(finalText: String): Boolean {
        if (finalText != text) return connection.commitText(finalText, 1)
        // Finishing in place avoids duplicating words the host already kept.
        // Unlike commitText it leaves a displaced cursor where the user tapped.
        val end = start + text.length
        val moved = confirmedCaret?.let { it != end } == true
        val finished = connection.finishComposingText()
        if (finished && moved) {
            try {
                connection.setSelection(end, end)
            } catch (_: RuntimeException) {
                // The editor can detach after it accepted the final text.
            }
        }
        return finished
    }

    private companion object {
        const val MAX_PENDING = 32
    }
}

// Snapshot scalar metadata only. EditorInfo itself can contain surrounding text.
private data class Field(val owner: String?, val id: Int, val name: String?, val type: Int) {
    val hasStableId: Boolean get() = !owner.isNullOrBlank() && id > 0
}

private fun EditorInfo.identity() = Field(packageName, fieldId, fieldName, inputType)
