package com.transcriber.app

import android.accessibilityservice.AccessibilityButtonController
import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.InputMethod
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent
import android.view.inputmethod.EditorInfo
import androidx.annotation.RequiresApi

/** Receives editor metadata and a write-only use of Android's accessibility IME connection. */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
class DictationPillService : AccessibilityService() {
    internal val editor = PillEditor(this)
    private val handler = Handler(Looper.getMainLooper())
    private var overlay: PillOverlay? = null
    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = finishEditor()
    }

    private val shortcut = object : AccessibilityButtonController.AccessibilityButtonCallback() {
        override fun onClicked(controller: AccessibilityButtonController) {
            overlay?.shortcut()
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        accessibilityButtonController.registerAccessibilityButtonCallback(shortcut)
        registerReceiver(screenOff, IntentFilter(Intent.ACTION_SCREEN_OFF), RECEIVER_NOT_EXPORTED)
    }

    override fun onCreateInputMethod(): InputMethod = object : InputMethod(this) {
        override fun onStartInput(attribute: EditorInfo, restarting: Boolean) {
            finishEditor()
            if (editor.begin(attribute)) {
                val window = overlay ?: PillOverlay(this@DictationPillService).also { overlay = it }
                window.observe()
            }
        }

        override fun onUpdateSelection(
            oldSelStart: Int,
            oldSelEnd: Int,
            newSelStart: Int,
            newSelEnd: Int,
            candidatesStart: Int,
            candidatesEnd: Int,
        ) {
            editor.updateSelection(newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        }

        override fun onFinishInput() = finishEditor()
    }

    fun keyboardVisibility(visible: Boolean) {
        val show = visible && editor.validField() && editor.allowed()
        if (show == editor.visible) return
        if (show) {
            handler.removeCallbacksAndMessages(null)
            editor.show()
            overlay?.show()
        } else {
            editor.invalidate()
            overlay?.hide()
            handler.postDelayed({ overlay?.releaseEngine() }, releaseDelayMs)
        }
    }

    private fun finishEditor() {
        editor.active = false
        keyboardVisibility(false)
        overlay?.stopObserving()
    }

    override fun onInterrupt() = finishEditor()

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        overlay?.refreshInsets()
    }

    override fun onDestroy() {
        finishEditor()
        handler.removeCallbacksAndMessages(null)
        overlay?.releaseEngine()
        overlay = null
        if (instance === this) {
            accessibilityButtonController.unregisterAccessibilityButtonCallback(shortcut)
            unregisterReceiver(screenOff)
            instance = null
        }
        super.onDestroy()
    }

    companion object {
        private const val releaseDelayMs = 30_000L
        private var instance: DictationPillService? = null

        fun restorePosition() {
            instance?.overlay?.restorePosition()
        }

        fun disable(): Boolean {
            val service = instance ?: return false
            service.finishEditor()
            service.disableSelf()
            return true
        }
    }
}
