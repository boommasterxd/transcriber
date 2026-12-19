package com.transcriber.app

import android.content.Context
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.widget.FrameLayout
import kotlin.math.hypot

/** Use display coordinates: the window itself moves under the finger during a drag. */
class PillDragLayout(
    context: Context,
    private val move: (Float, Float) -> Unit,
    private val save: () -> Unit,
) : FrameLayout(context) {
    private val threshold = ViewConfiguration.get(context).scaledTouchSlop
    private var x = 0f
    private var y = 0f
    var onOutside: (() -> Unit)? = null

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked != MotionEvent.ACTION_OUTSIDE) return super.dispatchTouchEvent(event)
        onOutside?.invoke()
        return false
    }

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            x = event.rawX
            y = event.rawY
        }
        // A drag started before Flutter's RecordHold deadline moves the window.
        // After the hold, all movement belongs to the same dictation pointer.
        return event.actionMasked == MotionEvent.ACTION_MOVE &&
            event.eventTime - event.downTime < holdDelayMs &&
            hypot(event.rawX - x, event.rawY - y) > threshold
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> {
                move(event.rawX - x, event.rawY - y)
                x = event.rawX
                y = event.rawY
            }
            MotionEvent.ACTION_UP -> save()
        }
        return true
    }

    private companion object {
        const val holdDelayMs = 350L
    }
}
