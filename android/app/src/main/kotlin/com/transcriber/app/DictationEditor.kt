package com.transcriber.app

import android.view.inputmethod.EditorInfo

/** Operations shared by the input method and the narrower, commit-only overlay. */
abstract class DictationEditor {
    internal val selection = EditorSelection()
    abstract val sessionId: String
    open val canInsert: Boolean get() = selection.available

    fun bindSelection() = selection.bind()
    abstract fun accepts(candidate: String?): Boolean
    abstract fun invalidate()
    abstract fun state(microphoneGranted: Boolean): Map<String, Any>
    abstract fun write(text: String, composing: Boolean, recovery: Boolean = false): Boolean
    abstract fun clearComposition(): Boolean
}

/** Only offsets are retained. Moving either endpoint revokes a replacement until the next take. */
internal class EditorSelection {
    private var start = -1
    private var end = -1
    private var revoked = false
    var available = false
        private set
    var replacing = false
        private set

    val selected: Boolean? get() = (start != end).takeIf { available }
    val caret: Int get() = if (selected == false) start else -1
    val writable: Boolean get() = available && !revoked && replacing == (start != end)

    fun reset(info: EditorInfo?) {
        replacing = false
        revoked = false
        update(info?.initialSelStart ?: -1, info?.initialSelEnd ?: -1, false)
    }

    fun matches(info: EditorInfo): Boolean =
        available && !revoked && start >= 0 && start == info.initialSelStart && end == info.initialSelEnd

    fun update(from: Int, to: Int, composing: Boolean) {
        available = !composing && from >= 0 && to >= 0
        val moved = start != from || end != to
        if (replacing && (!available || moved)) revoked = true
        start = from
        end = to
    }

    fun bind() {
        replacing = selected == true
        revoked = false
    }

    // Consume a replacement before dispatch, even if delivery is uncertain.
    fun acceptFinal(text: String, recovery: Boolean): Boolean {
        if (replacing) revoked = true
        return (!replacing || !recovery) && text.isNotBlank()
    }

    // A host may omit a caret callback after finishing our own composition.
    // Keep allowing a new take, but never infer a selection or an offset.
    fun afterComposition() {
        start = -1
        end = -1
        available = true
    }
}
