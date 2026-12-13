package com.transcriber.app

import android.os.Build
import android.view.KeyEvent
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Applies session-checked keyboard method calls to Android editor APIs. */
class ImeMethodHandler(
    private val service: TranscriberInputMethodService,
    messenger: BinaryMessenger,
    private val editor: ImeEditorContext,
    private val recorder: PcmAudioRecorder,
) {
    private val channel = MethodChannel(messenger, channelName)
    private val recording = ImeRecorderQueue(recorder)
    private var disposed = false

    fun register() {
        channel.setMethodCallHandler(::handle)
    }

    internal fun stopCapture() = recording.stop()

    internal fun dispose() {
        disposed = true
        stopCapture()
        channel.setMethodCallHandler(null)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) return result.invalidSession()
        when (call.method) {
            "getEditorState" -> result.success(editor.state(recorder.hasPermission()))
            "startRecording", "pauseRecording", "resumeRecording", "stopRecording" -> handleRecording(call, result)
            "setComposingText" -> editText(call, result, composing = true)
            "commitText" -> editText(call, result, composing = false)
            "clearComposingText" -> clearComposingText(call, result)
            "deleteBackward" -> deleteBackward(call, result)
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
                val sampleRate = call.argument<Int>("sampleRate")
                when {
                    sampleRate == null || sampleRate !in supportedSampleRates -> result.invalidSession()
                    !recorder.hasPermission() ->
                        result.error("microphone_denied", "Microphone permission is not granted.", null)
                    else -> recording.start(sampleRate) { started ->
                        replyToChange(started) {
                            result.error("audio_start_failed", "Unable to start microphone capture.", null)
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
        val connection = service.currentInputConnection
        val changed = when {
            !editor.accepts(sessionId) -> false
            composing -> connection?.let { editor.setComposition(it, text) } ?: false
            else -> connection?.let { editor.commitComposition(it, text) } ?: false
        }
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

    private fun deleteBackward(call: MethodCall, result: MethodChannel.Result) {
        val deletedCodePoints = if (editor.accepts(call.argument("sessionId"))) {
            service.currentInputConnection?.let(::deleteBackward) ?: 0
        } else {
            0
        }
        result.success(deletedCodePoints)
    }

    private fun deleteBackward(connection: InputConnection): Int {
        val selection = connection.getSelectedText(0)
        return when {
            !selection.isNullOrEmpty() && connection.commitText("", cursorPosition) ->
                Character.codePointCount(selection, 0, selection.length)
            connection.deleteSurroundingTextInCodePoints(1, 0) -> 1
            else -> {
                val down = connection.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL))
                val up = connection.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_DEL))
                if (down || up) 1 else 0
            }
        }
    }

    private fun switchBack(): Boolean = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        service.switchToPreviousInputMethod()
    } else {
        val token = service.window.window?.attributes?.token
        token != null && service.getSystemService(InputMethodManager::class.java)
            .switchToLastInputMethod(token)
    }

    private companion object {
        const val channelName = "app/keyboard/ime"
        const val cursorPosition = 1
        val supportedSampleRates = setOf(16_000, 24_000)
    }
}

private fun MethodChannel.Result.invalidSession() =
    error("invalid_session", "The editor session is no longer active.", null)
