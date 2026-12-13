package com.transcriber.app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Exposes IME status, explicit Android actions, and IME window appearance. */
class KeyboardSettingsChannel(
    private val context: Context,
    messenger: BinaryMessenger,
    private val updateLightNavigationBar: ((Boolean) -> Boolean)? = null,
) {
    private val channel = MethodChannel(messenger, channelName)

    fun register() {
        channel.setMethodCallHandler { call, result ->
            if (BuildConfig.STANDARD_EDITION && call.method in pillActions) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            when (call.method) {
                "getStatus" -> result.success(status())
                "positionPill" -> result.success(positionPill(call.arguments as? Int))
                "openPillSettings" -> result.success(start(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)))
                "disablePill" -> result.success(
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && DictationPillService.disable(),
                )
                "openInputMethodSettings" -> result.success(openInputMethodSettings())
                "showInputMethodPicker" -> result.success(showInputMethodPicker())
                "openAppSettings" -> result.success(openAppSettings())
                "setLightNavigationBar" -> {
                    val lightBackground = call.argument<Boolean>("lightBackground")
                    if (lightBackground == null) {
                        result.error("invalid_argument", "lightBackground is required", null)
                    } else {
                        result.success(updateLightNavigationBar?.invoke(lightBackground) ?: false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun positionPill(index: Int?): Boolean {
        val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        if (!supported || index == null || index !in 0..resetPosition) return false
        val preferences = context.getSharedPreferences("dictation_pill", Context.MODE_PRIVATE).edit()
        if (index == resetPosition) {
            preferences.remove("horizontal").remove("vertical")
        } else {
            preferences.putFloat("horizontal", index / 2f).putFloat("vertical", -1f)
        }
        preferences.apply()
        DictationPillService.restorePosition()
        return true
    }

    private fun status(): Map<String, Any> {
        val manager = context.getSystemService(InputMethodManager::class.java)
        val component = ComponentName(context, TranscriberInputMethodService::class.java)
        val enabled = manager.enabledInputMethodList.any {
            ComponentName.unflattenFromString(it.id) == component
        }
        val selected = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.DEFAULT_INPUT_METHOD,
        ) == component.flattenToShortString()
        val state = mutableMapOf<String, Any>(
            "enabled" to enabled,
            "selected" to selected,
            "keyboardLabel" to context.applicationInfo.loadLabel(context.packageManager).toString(),
        )
        if (!BuildConfig.STANDARD_EDITION && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            state["pillLabel"] = context.getString(R.string.pill_label)
            val pill = ComponentName(context, DictationPillService::class.java)
            val services = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            )
            state["pill"] = services.orEmpty().split(':').any { ComponentName.unflattenFromString(it) == pill }
        }
        return state
    }

    private fun openInputMethodSettings(): Boolean = start(
        Intent(Settings.ACTION_INPUT_METHOD_SETTINGS),
    )

    private fun showInputMethodPicker(): Boolean {
        context.getSystemService(InputMethodManager::class.java).showInputMethodPicker()
        return true
    }

    private fun openAppSettings(): Boolean = start(
        Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${context.packageName}"),
        ),
    )

    private fun start(intent: Intent): Boolean {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
        return true
    }

    private companion object {
        val pillActions = setOf("positionPill", "openPillSettings", "disablePill")
        const val resetPosition = 3
        const val channelName = "app/keyboard/settings"
    }
}
