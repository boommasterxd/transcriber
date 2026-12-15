package com.transcriber.app

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

/** Serial background work keeps package-manager calls off the Flutter UI thread. */
internal class LauncherIconChannel(context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(
        messenger,
        "app/launcher_icon",
        StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    )

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "setAccent") {
                result.notImplemented()
            } else {
                val accent = call.arguments as? String
                try {
                    LauncherIcons.select(context, accent)
                    result.success(null)
                } catch (_: IllegalArgumentException) {
                    result.error("invalid_icon", "Unknown launcher icon", null)
                } catch (_: SecurityException) {
                    result.error("icon_unavailable", "Cannot change the launcher icon", null)
                }
            }
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)
}

/** The main activity and audio target stay enabled, only launcher aliases change. */
internal object LauncherIcons {
    private val accents = listOf("blue", "violet", "emerald", "amber", "magenta", "wine")

    // A settings screen can also be opened from the separate share engine.
    @Synchronized
    fun select(context: Context, accent: String?) {
        val selected = requireNotNull(accent?.takeIf { it in accents })
        val manager = context.packageManager
        // Put the destination first for releases without an atomic batch API.
        val order = listOf(selected) + (accents - selected)
        val changes = order.mapNotNull { name ->
            val alias = ComponentName(context, "com.transcriber.app.launcher.$name")
            val desired = when {
                name == selected && name != "blue" -> PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                name != selected && name == "blue" -> PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                else -> PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
            }
            if (manager.getComponentEnabledSetting(alias) == desired) null else alias to desired
        }
        if (changes.isEmpty()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            manager.setComponentEnabledSettings(
                changes.map { (alias, state) ->
                    PackageManager.ComponentEnabledSetting(alias, state, PackageManager.DONT_KILL_APP)
                },
            )
        } else {
            changes.forEach { (alias, state) ->
                manager.setComponentEnabledSetting(alias, state, PackageManager.DONT_KILL_APP)
            }
        }
    }
}
