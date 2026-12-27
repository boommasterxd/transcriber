package com.transcriber.app

import android.app.KeyguardManager
import android.content.ComponentName
import android.os.Build
import android.provider.Settings
import android.view.inputmethod.EditorInfo
import androidx.annotation.RequiresApi

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
internal class PillEditor(
    private val service: DictationPillService,
    private val writer: () -> PillWriter? = {
        service.inputMethod?.currentInputConnection?.let { target ->
            PillWriter { text -> target.commitText(text, 1, null) }
        }
    },
) : DictationEditor() {
    private val gate = EditorSessionGate()
    var active = false

    override val sessionId: String
        get() = gate.sessionId

    val visible: Boolean
        get() = gate.accepts(sessionId)

    fun begin(attribute: EditorInfo): Boolean {
        selection.reset(attribute)
        active = EditorFieldPolicy.isSupported(attribute) && allowed()
        return active
    }

    fun updateSelection(start: Int, end: Int, composingStart: Int, composingEnd: Int) {
        selection.update(start, end, composingStart >= 0 || composingEnd >= 0)
    }

    fun show() {
        gate.startEditor(true)
        gate.setVisible(true)
    }

    fun allowed(): Boolean {
        val ime = Settings.Secure.getString(service.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
        val keyboard = ComponentName(service, TranscriberInputMethodService::class.java)
        return ime != null && ComponentName.unflattenFromString(ime) != keyboard &&
            !service.getSystemService(KeyguardManager::class.java).isKeyguardLocked
    }

    fun validField(): Boolean {
        val method = service.inputMethod ?: return false
        return active && method.currentInputStarted && writer() != null &&
            EditorFieldPolicy.isSupported(method.currentInputEditorInfo)
    }

    override fun accepts(candidate: String?): Boolean = gate.accepts(candidate) && validField()

    override fun state(microphoneGranted: Boolean): Map<String, Any> {
        val enabled = accepts(sessionId)
        return mapOf(
            "sessionId" to sessionId,
            "visible" to enabled,
            "supported" to enabled,
            "microphoneGranted" to microphoneGranted,
        )
    }

    // AccessibilityInputConnection has no composing region. Never edit provisional text.
    override fun write(text: String, composing: Boolean, recovery: Boolean): Boolean {
        val connection = writer()
        val writable = selection.writable && accepts(sessionId) && allowed()
        return when {
            !writable || connection == null -> false
            composing -> true
            !selection.acceptFinal(text, recovery) -> false
            else -> {
                connection.insert(text)
                true
            }
        }
    }

    override fun clearComposition(): Boolean = true

    override fun invalidate() = gate.invalidate()
}

/** The pill deliberately gets no read, replace-all or deletion operations. */
internal fun interface PillWriter {
    fun insert(text: String)
}
