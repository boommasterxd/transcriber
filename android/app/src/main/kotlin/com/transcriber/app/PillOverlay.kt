package com.transcriber.app

import android.content.res.Configuration
import android.graphics.PixelFormat
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import androidx.annotation.RequiresApi
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/** A non-focusable window, anchored to the keyboard edge, with no global overlay permission. */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
class PillOverlay(private val service: DictationPillService) {
    private val manager = service.getSystemService(WindowManager::class.java)
    private var metrics = manager.currentWindowMetrics
    private val placement = PillPlacement(service)
    private var engine: FlutterEngine? = null
    private var content: FlutterView? = null
    private lateinit var publisher: ImeEventPublisher
    private lateinit var recorder: PcmAudioRecorder
    private lateinit var methodHandler: ImeMethodHandler
    private val layout = params()
    private val monitor = View(service)
    private val window = PillDragLayout(service, ::position, placement::save).apply {
        onOutside = placement::outside
        addOnLayoutChangeListener { view, _, _, _, _, _, _, _, _ -> placement.updateTouches(view) }
    }
    private var observing = false
    private var showing = false

    fun observe() {
        if (observing) return
        observing = true
        monitor.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        monitor.setOnApplyWindowInsetsListener { _, insets ->
            monitor.post(::refreshInsets)
            insets
        }
        monitor.addOnLayoutChangeListener(onLayout)
        // Only this one-pixel, non-touchable view participates in keyboard resizing.
        // Its layout changes also cover keyboards opened after the editor gained focus.
        val sensor = params()
        sensor.flags = sensor.flags or LayoutParams.FLAG_NOT_TOUCHABLE
        sensor.flags = sensor.flags or LayoutParams.FLAG_ALT_FOCUSABLE_IM
        sensor.height = LayoutParams.MATCH_PARENT
        sensor.setFitInsetsTypes(WindowInsets.Type.ime())
        manager.addView(monitor, sensor)
    }

    private val onLayout = View.OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
        monitor.post(::refreshInsets)
    }

    fun refreshInsets() {
        if (!observing) return
        metrics = manager.currentWindowMetrics
        val current = metrics.windowInsets
        val config = service.resources.configuration
        val hardware = config.keyboard == Configuration.KEYBOARD_QWERTY &&
            config.hardKeyboardHidden == Configuration.HARDKEYBOARDHIDDEN_NO
        service.keyboardVisibility(current.isVisible(WindowInsets.Type.ime()) || hardware)
        if (showing) position()
    }

    fun stopObserving() {
        if (!observing) return
        observing = false
        monitor.removeOnLayoutChangeListener(onLayout)
        manager.removeViewImmediate(monitor)
    }

    private fun createEngine() {
        val host = FlutterEngine(service.applicationContext)
        engine = host
        val messenger = host.dartExecutor.binaryMessenger
        publisher = ImeEventPublisher(messenger, service.editor)
        recorder = publisher.createRecorder(service)
        methodHandler = ImeMethodHandler(null, messenger, service.editor, recorder)
        methodHandler.register { window }
        publisher.register(recorder, methodHandler::stopCapture)
        KeyboardSettingsChannel(service, messenger).register()
        placement.bind(messenger, window) { enabled ->
            if (layout.watchOutside(enabled) && showing) manager.updateViewLayout(window, layout)
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        host.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "pillMain"))
        val texture = FlutterTextureView(service).apply { isOpaque = false }
        content = FlutterView(service, texture).also { window.addView(it) }
    }

    fun show() {
        if (showing) return
        if (engine == null) createEngine()
        placement.restore()
        position()
        manager.addView(window, layout)
        placement.updateTouches(window, force = true)
        content?.attachToFlutterEngine(checkNotNull(engine))
        showing = true
        engine?.lifecycleChannel?.appIsResumed()
        publisher.emitEditorState(recorder)
    }

    fun hide() {
        if (!showing) return
        showing = false
        methodHandler.stopCapture()
        publisher.emitEditorState(recorder)
        engine?.lifecycleChannel?.appIsInactive()
        engine?.lifecycleChannel?.appIsPaused()
        content?.detachFromFlutterEngine()
        manager.removeViewImmediate(window)
    }

    private fun position(dx: Float = 0f, dy: Float = 0f) {
        val oldX = layout.x
        val oldY = layout.y
        val oldWidth = layout.width
        val oldHeight = layout.height
        placement.position(layout, metrics, dx, dy)
        if (showing) placement.updateTouches(window)
        val changed = oldX != layout.x || oldY != layout.y || oldWidth != layout.width || oldHeight != layout.height
        if (showing && changed) manager.updateViewLayout(window, layout)
    }

    fun restorePosition() {
        placement.restore()
        if (showing) position()
    }

    fun shortcut() {
        val editor = service.editor
        if (showing && editor.accepts(editor.sessionId)) placement.shortcut(editor.sessionId)
    }

    fun releaseEngine() {
        hide()
        engine?.lifecycleChannel?.appIsDetached()
        if (engine != null) methodHandler.dispose()
        placement.unbind()
        engine?.closeKeyboardStorage()
        engine = null
        window.removeAllViews()
        content = null
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun LayoutParams.watchOutside(enabled: Boolean): Boolean {
    val flag = LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH
    if ((flags and flag != 0) == enabled) return false
    flags = if (enabled) flags or flag else flags and flag.inv()
    return true
}

private fun params() = LayoutParams(
    1,
    1,
    LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
    LayoutParams.FLAG_NOT_FOCUSABLE or LayoutParams.FLAG_NOT_TOUCH_MODAL or
        LayoutParams.FLAG_SECURE or LayoutParams.FLAG_HARDWARE_ACCELERATED or LayoutParams.FLAG_LAYOUT_IN_SCREEN,
    PixelFormat.TRANSLUCENT,
).apply {
    gravity = Gravity.TOP or Gravity.LEFT
    softInputMode = LayoutParams.SOFT_INPUT_ADJUST_NOTHING
    setFitInsetsTypes(0)
}
