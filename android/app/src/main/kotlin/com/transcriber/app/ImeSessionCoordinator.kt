package com.transcriber.app

import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.FrameLayout
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/** Coordinates IME lifecycle resources without owning editor or channel behavior. */
class ImeSessionCoordinator(
    private val service: TranscriberInputMethodService,
) {
    private lateinit var engine: FlutterEngine
    private var flutterView: FlutterView? = null
    private lateinit var recorder: PcmAudioRecorder
    private lateinit var editor: ImeEditorContext
    private lateinit var events: ImeEventPublisher
    private lateinit var methodHandler: ImeMethodHandler

    fun create() {
        engine = FlutterEngine(service.applicationContext)
        editor = ImeEditorContext(service)
        events = ImeEventPublisher(engine.dartExecutor.binaryMessenger, editor)
        recorder = events.createRecorder(service)
        methodHandler = ImeMethodHandler(service, engine.dartExecutor.binaryMessenger, editor, recorder)
        methodHandler.register { service.window.window?.decorView }
        events.register(recorder, methodHandler::stopCapture)
        KeyboardSettingsChannel(
            service,
            engine.dartExecutor.binaryMessenger,
            service.requestLightNavigationBar,
        ).register()
        startDartEntrypoint()
    }

    fun createInputView(): View {
        // Android can replace the input frame without destroying the service.
        // Its old frame still owns the previous view. Only the engine is shared.
        flutterView?.detachFromFlutterEngine()
        val view = FlutterView(service)
        flutterView = view
        view.attachToFlutterEngine(engine)
        return FixedHeightInputView(
            service,
            (keyboardHeightDp * service.resources.displayMetrics.density).toInt(),
        ).apply {
            addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        }
    }

    fun windowShown() {
        editor.visible = true
        engine.lifecycleChannel.appIsResumed()
        events.emitEditorState(recorder)
    }

    fun windowHidden() {
        editor.visible = false
        methodHandler.stopCapture()
        editor.invalidate()
        events.emitEditorState(recorder)
        engine.lifecycleChannel.appIsInactive()
    }

    fun startInput(attribute: EditorInfo?, restarting: Boolean) {
        if (restarting && editor.refresh(attribute)) return
        methodHandler.stopCapture()
        editor.visible = false
        editor.start(attribute)
        events.emitEditorState(recorder)
    }

    fun startInputView(info: EditorInfo?, restarting: Boolean) {
        if (restarting && editor.refresh(info)) return
        methodHandler.stopCapture()
        editor.start(service.currentInputEditorInfo)
        editor.visible = true
        events.emitEditorState(recorder)
    }

    fun updateSelection(selectionStart: Int, selectionEnd: Int, candidatesStart: Int, candidatesEnd: Int) {
        editor.updateSelection(selectionStart, selectionEnd, candidatesStart, candidatesEnd)
    }

    fun finishInput() {
        methodHandler.stopCapture()
        editor.invalidate()
        events.emitEditorState(recorder)
    }

    fun destroy() {
        methodHandler.dispose()
        editor.invalidate()
        engine.lifecycleChannel.appIsDetached()
        flutterView?.detachFromFlutterEngine()
        flutterView = null
        engine.closeKeyboardStorage()
    }

    private fun startDartEntrypoint() {
        val loader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) {
            loader.startInitialization(service.applicationContext)
            loader.ensureInitializationComplete(service.applicationContext, null)
        }
        val entrypoint = DartExecutor.DartEntrypoint(loader.findAppBundlePath(), keyboardEntrypoint)
        engine.dartExecutor.executeDartEntrypoint(entrypoint)
    }

    private companion object {
        const val keyboardEntrypoint = "keyboardMain"
        const val keyboardHeightDp = 312
    }
}

/** Gives Android's WRAP_CONTENT IME host a bounded, keyboard-sized measurement. */
private class FixedHeightInputView(
    context: Context,
    private val desiredHeight: Int,
) : FrameLayout(context) {
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val availableHeight = if (MeasureSpec.getMode(heightMeasureSpec) == MeasureSpec.UNSPECIFIED) {
            desiredHeight
        } else {
            MeasureSpec.getSize(heightMeasureSpec)
        }
        val measuredHeight = minOf(desiredHeight, availableHeight)
        super.onMeasure(
            widthMeasureSpec,
            MeasureSpec.makeMeasureSpec(measuredHeight, MeasureSpec.EXACTLY),
        )
    }
}
