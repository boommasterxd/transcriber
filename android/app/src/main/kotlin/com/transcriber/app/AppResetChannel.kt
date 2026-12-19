package com.transcriber.app

import android.app.ActivityManager
import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Let Android clear the entire package, including the other Flutter engines. */
internal class AppResetChannel(context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "app/reset")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "clearLocalData") {
                result.notImplemented()
            } else {
                result.success(clearLocalData(context))
            }
        }
    }

    private fun clearLocalData(context: Context): Boolean = try {
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        LauncherIcons.select(context, "blue")
        DictationPillService.disable()
        manager.clearApplicationUserData()
    } catch (_: SecurityException) {
        false
    } catch (_: IllegalArgumentException) {
        false
    }

    fun dispose() = channel.setMethodCallHandler(null)
}
