package com.transcriber.app

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val CLOSE_TIMEOUT_MS = 2500L

/** Allow Drift to disconnect without blocking Android service teardown. */
internal fun FlutterEngine.closeKeyboardStorage() {
    val handler = Handler(Looper.getMainLooper())
    var closed = false
    val finish = Runnable {
        if (!closed) {
            closed = true
            destroy()
        }
    }
    val result = object : MethodChannel.Result {
        override fun success(result: Any?) = complete()
        override fun error(code: String, message: String?, details: Any?) = complete()
        override fun notImplemented() = complete()

        private fun complete() {
            handler.removeCallbacks(finish)
            handler.post(finish)
        }
    }
    handler.postDelayed(finish, CLOSE_TIMEOUT_MS)
    MethodChannel(dartExecutor.binaryMessenger, "transcriber/keyboard_shutdown").invokeMethod("close", null, result)
}
