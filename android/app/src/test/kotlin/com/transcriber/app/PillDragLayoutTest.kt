package com.transcriber.app

import android.view.MotionEvent
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class PillDragLayoutTest {
    @Test
    fun immediateDragsMoveTheWindowButHeldPointersStayWithDictation() {
        val view = PillDragLayout(RuntimeEnvironment.getApplication(), { _, _ -> }, {})
        fun intercept(time: Long, action: Int, x: Float): Boolean {
            val event = MotionEvent.obtain(0, time, action, x, 20f, 0)
            return try {
                view.onInterceptTouchEvent(event)
            } finally {
                event.recycle()
            }
        }
        assertFalse(intercept(0, MotionEvent.ACTION_DOWN, 0f))
        assertTrue(intercept(80, MotionEvent.ACTION_MOVE, 160f))
        assertFalse(intercept(0, MotionEvent.ACTION_DOWN, 0f))
        assertFalse(intercept(500, MotionEvent.ACTION_MOVE, 160f))
    }
}
