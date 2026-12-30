package org.rsapps.rewizyta

import android.content.Context
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.widget.FrameLayout
import kotlin.math.abs

/**
 * Drags the card up and down and tells a tap from a drag: a finger that moves less than the touch
 * slop is still a tap, so the close button keeps working.
 */
class DraggableFrame(
    context: Context,
    /** Whether what is under the finger scrolls that way itself. */
    private val scrolls: (x: Float, y: Float, direction: Int) -> Boolean,
    private val dragStart: () -> Int,
    private val dragTo: (top: Int) -> Unit,
    private val dragEnd: () -> Unit,
    private val tap: (MotionEvent) -> Unit,
) : FrameLayout(context) {
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var downX = 0f
    private var downY = 0f
    private var startTop = 0
    private var dragging = false
    private var moving = false

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                // Screen coordinates: the window moves under the finger.
                downX = event.rawX
                downY = event.rawY
                startTop = dragStart()
                dragging = false
                moving = false
                super.dispatchTouchEvent(event)
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                val moved = event.rawY - downY
                // Scroll or drag is decided once, and holds until the finger lifts.
                if (!moving && abs(moved) > slop) {
                    moving = true
                    dragging = !scrolls(downX, downY, if (moved > 0) -1 else 1)
                    if (dragging) cancelChildren(event)
                }
                if (dragging) {
                    dragTo(startTop + moved.toInt())
                    return true
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> if (dragging) {
                dragging = false
                dragEnd()
                return true
            }
        }
        super.dispatchTouchEvent(event)
        val held = event.eventTime - event.downTime
        if (event.actionMasked == MotionEvent.ACTION_UP &&
            !moving &&
            abs(event.rawX - downX) <= slop &&
            held < ViewConfiguration.getLongPressTimeout()
        ) {
            tap(event)
        }
        return true
    }

    private fun cancelChildren(event: MotionEvent) {
        val cancel = MotionEvent.obtain(event)
        cancel.action = MotionEvent.ACTION_CANCEL
        super.dispatchTouchEvent(cancel)
        cancel.recycle()
    }
}

/** Whether the screen point is on [view]. */
fun isOn(view: View, x: Float, y: Float): Boolean {
    val at = IntArray(2)
    view.getLocationOnScreen(at)
    return x >= at[0] && x < at[0] + view.width && y >= at[1] && y < at[1] + view.height
}
