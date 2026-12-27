package com.transcriber.app

import android.os.Build
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Applies session-checked keyboard method calls to Android editor APIs. */
class ImeMethodHandler(
    private val service: TranscriberInputMethodService?,
    messenger: BinaryMessenger,
    private val editor: DictationEditor,
    private val recorder: PcmAudioRecorder,
) {
    private val channel = MethodChannel(messenger, channelName)
    private val recording = ImeRecorderQueue(recorder)
    private var disposed = false

    private lateinit var inputView: () -> View?

    fun register(view: () -> View?) {
        inputView = view
        channel.setMethodCallHandler(::handle)
    }

    internal fun stopCapture() {
        inputView()?.keepScreenOn = false
        recording.stop()
    }

    internal fun dispose() {
        disposed = true
        stopCapture()
        channel.setMethodCallHandler(null)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) return result.invalidSession()
        when (call.method) {
            "getEditorState" -> result.success(editor.state(recorder.hasPermission()))
            "keepScreenOn" -> {
                val id = call.argument<String>("sessionId")
                val enabled = call.argument<Boolean>("enabled") == true
                if (id == editor.sessionId && (!enabled || editor.accepts(id))) {
                    inputView()?.keepScreenOn = enabled
                }
                result.success(null)
            }
            "startRecording", "pauseRecording", "resumeRecording", "stopRecording" -> handleRecording(call, result)
            "setComposingText" -> editText(call, result, composing = true)
            "commitText" -> editText(call, result, composing = false)
            "clearComposingText" -> clearComposingText(call, result)
            "deleteBackward" -> result.success(deleteBackward(call.argument("sessionId")))
            "switchToPreviousInputMethod" -> result.success(switchBack())
            else -> result.notImplemented()
        }
    }

    private fun handleRecording(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        if (!editor.accepts(sessionId)) {
            if (call.method == "stopRecording") result.success(false) else result.invalidSession()
            return
        }
        fun replyToChange(changed: Boolean, failed: () -> Unit) {
            if (disposed) return
            when {
                !editor.accepts(sessionId) -> {
                    if (changed) stopCapture()
                    result.invalidSession()
                }
                changed -> result.success(true)
                else -> failed()
            }
        }
        val stateReply: (Boolean) -> Unit = { changed ->
            replyToChange(changed) {
                result.error("audio_state_failed", "Unable to change microphone capture.", null)
            }
        }
        when (call.method) {
            "startRecording" -> {
                val sampleRate = call.captureRate(editor)
                when {
                    sampleRate == null -> result.invalidSession()
                    !recorder.hasPermission() ->
                        result.error("microphone_denied", "Microphone permission is not granted.", null)
                    else -> {
                        editor.bindSelection()
                        recording.start(sampleRate) { started ->
                            replyToChange(started) {
                                result.error("audio_start_failed", "Unable to start microphone capture.", null)
                            }
                        }
                    }
                }
            }
            "pauseRecording" -> recording.pause(stateReply)
            "resumeRecording" -> recording.resume(stateReply)
            "stopRecording" -> recording.stop { stopped ->
                if (!disposed) result.success(stopped && editor.accepts(sessionId))
            }
        }
    }

    private fun editText(call: MethodCall, result: MethodChannel.Result, composing: Boolean) {
        val sessionId = call.argument<String>("sessionId")
        val text = call.argument<String>("text") ?: ""
        val recovery = call.argument<Boolean>("recovery") == true
        val changed = editor.accepts(sessionId) && editor.write(text, composing, recovery)
        result.success(changed)
    }

    private fun clearComposingText(call: MethodCall, result: MethodChannel.Result) {
        val changed = if (editor.accepts(call.argument("sessionId"))) {
            editor.clearComposition()
        } else {
            false
        }
        result.success(changed)
    }

    private fun deleteBackward(sessionId: String?): Int {
        val ime = editor as? ImeEditorContext
        val connection = ime?.activeConnection
        if (ime == null || connection == null || !ime.accepts(sessionId)) return 0
        val selection = ime.hasSelection
        ime.hasSelection = null
        val deleted = when (selection) {
            true -> connection.commitText("", 1)
            false -> connection.deleteSurroundingTextInCodePoints(1, 0)
            // Let the host resolve its selection when the offsets are unknown.
            null -> false
        }
        return if (deleted || connection.sendDeleteKey()) 1 else 0
    }

    private fun switchBack(): Boolean {
        val ime = service?.takeIf { it.isInputViewShown } ?: return false
        val manager = ime.getSystemService(InputMethodManager::class.java)
        val switched = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            ime.switchToPreviousInputMethod()
        } else {
            val token = ime.window.window?.attributes?.token
            token != null && manager.switchToLastInputMethod(token)
        }
        // Android may have no usable previous keyboard, for example after it was disabled.
        if (!switched) manager.showInputMethodPicker()
        return switched
    }

    private companion object {
        const val channelName = "app/keyboard/ime"
        val supportedSampleRates = setOf(16_000, 24_000)

        fun MethodCall.captureRate(editor: DictationEditor): Int? =
            argument<Int>("sampleRate")?.takeIf { editor.canInsert && it in supportedSampleRates }
    }
}

private fun InputConnection.sendDeleteKey(): Boolean {
    val down = sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL))
    val up = sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_DEL))
    return down || up
}

private fun MethodChannel.Result.invalidSession() =
    error("invalid_session", "The editor session is no longer active.", null)
