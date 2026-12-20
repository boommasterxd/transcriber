package com.transcriber.app

import android.content.Context
import android.graphics.Rect
import android.graphics.Region
import android.os.Build
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager.LayoutParams
import android.view.WindowMetrics
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

/** Keep one texture throughout a dictation. Only the painted pill accepts touches. */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
internal class PillPlacement(private val context: Context) {
    private val prefs = context.getSharedPreferences("dictation_pill", Context.MODE_PRIVATE)
    private var horizontal = prefs.getFloat("horizontal", 1f)
    private var vertical = prefs.getFloat("vertical", -1f)
    private val anchorY get() = if (vertical < 0f) 1f else vertical
    private val anchor get() = listOf(horizontal.toDouble(), anchorY.toDouble())
    private var channel: MethodChannel? = null
    private var pillWidth = 0
    private var pillHeight = 0
    private val touchBounds = Rect()

    fun bind(messenger: BinaryMessenger, window: View, watchOutside: (Boolean) -> Unit) {
        channel = MethodChannel(messenger, "app/dictation/pillWindow").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "anchor" -> result.success(anchor)
                    "size" -> {
                        val size = call.arguments as List<*>
                        pillWidth = size.first() as Int
                        pillHeight = size[1] as Int
                        watchOutside(size[2] == true)
                        updateTouches(window)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun unbind() {
        channel?.setMethodCallHandler(null)
        channel = null
        pillWidth = 0
        pillHeight = 0
    }

    fun restore() {
        horizontal = prefs.getFloat("horizontal", 1f)
        vertical = prefs.getFloat("vertical", -1f)
        channel?.invokeMethod("anchor", anchor)
    }

    fun outside() {
        channel?.invokeMethod("outside", null)
    }

    fun shortcut(sessionId: String) {
        channel?.invokeMethod("shortcut", sessionId)
    }

    fun save() {
        prefs.edit().putFloat("horizontal", horizontal).putFloat("vertical", vertical).apply()
    }

    fun updateTouches(window: View, force: Boolean = false) {
        // A reattached Flutter view has a new surface even at identical bounds.
        if (force) touchBounds.setEmpty()
        val surface = window.rootSurfaceControl ?: return
        val width = pillWidth.coerceAtMost(window.width)
        val height = pillHeight.coerceAtMost(window.height)
        val x = ((window.width - width) * horizontal).roundToInt()
        val y = ((window.height - height) * anchorY).roundToInt()
        val bounds = Rect(x, y, x + width, y + height)
        bounds.inset(dp(shadowX), dp(shadowY))
        if (force || touchBounds != bounds) {
            touchBounds.set(bounds)
            surface.setTouchableRegion(Region(bounds))
        }
    }

    fun position(layout: LayoutParams, metrics: WindowMetrics, dx: Float, dy: Float) {
        val safe = metrics.windowInsets.getInsets(
            WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
        )
        val area = Rect(metrics.bounds)
        area.inset(safe)
        area.inset(dp(edgeGap), dp(edgeGap))
        layout.width = minOf(dp(maxWidth), area.width().coerceAtLeast(1))
        val keyboard = metrics.windowInsets.getInsets(WindowInsets.Type.ime()).bottom
        val bottomGap = (keyboard - safe.bottom).coerceAtLeast(0)
        // Keep the texture stable across pill states while reserving room for enlarged text.
        val fontScale = context.resources.configuration.fontScale.coerceAtLeast(1f)
        val availableHeight = if (vertical < 0f) {
            val oneLine = dp(controlsAndInsets) + (dp(draftLine) * fontScale).roundToInt()
            (area.height() - bottomGap).coerceAtLeast(oneLine)
        } else {
            area.height()
        }
        val scaledHeight = (dp(baseHeight) * fontScale).roundToInt()
        layout.height = minOf(scaledHeight, availableHeight, area.height().coerceAtLeast(1))
        val yRange = (area.height() - layout.height).coerceAtLeast(0)
        if (dx != 0f || dy != 0f) {
            drag(area, bottomGap, dx, dy)
        }
        layout.x = area.left + (horizontal * (area.width() - layout.width)).roundToInt()
        val defaultY = (yRange - bottomGap).coerceAtLeast(0)
        layout.y = area.top + if (vertical < 0) defaultY else (vertical * yRange).roundToInt()
    }

    private fun drag(area: Rect, bottomGap: Int, dx: Float, dy: Float) {
        // A compact pill has more travel than its transparent host.
        val rangeX = (area.width() - pillWidth).coerceAtLeast(1)
        val rangeY = (area.height() - pillHeight).coerceAtLeast(1)
        if (vertical < 0) vertical = (1f - bottomGap.toFloat() / rangeY).coerceAtLeast(0f)
        horizontal = (horizontal + dx / rangeX).coerceIn(0f, 1f)
        vertical = (vertical + dy / rangeY).coerceIn(0f, 1f)
        channel?.invokeMethod("anchor", anchor)
    }

    private fun dp(value: Int) = (value * context.resources.displayMetrics.density).roundToInt()

    private companion object {
        // Flutter keeps one transparent surface for the controls and up to
        // five preview lines. Only the painted face accepts input.
        const val maxWidth = 410
        const val baseHeight = 220

        // Flutter needs a 56dp bar, two 9dp shadows and at least 8dp above the draft.
        const val controlsAndInsets = 84
        const val draftLine = 22
        const val shadowX = 10
        const val shadowY = 9
        const val edgeGap = 3
    }
}
