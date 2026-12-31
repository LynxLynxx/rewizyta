package org.rsapps.rewizyta

import android.content.BroadcastReceiver
import android.content.ComponentCallbacks
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.media.AudioManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.View.MeasureSpec
import android.view.WindowInsets
import android.view.WindowManager

/**
 * The card over a ringing phone: an overlay window as large as the card, which never takes focus,
 * so the phone's own call screen keeps every touch outside it.
 *
 * It goes with its close button, with a new call, when the call ends and, only while the phone
 * rings, when the screen turns off. The end comes from [PostCallActivity] and from the audio
 * mode, neither of which needs a permission. A silent ringer leaves the mode normal, so should
 * Telecom stay quiet too, [RINGING_LIMIT_MILLIS] closes a card whose call was never answered.
 */
object CallerCard {
    private const val DELAY_MILLIS = 3_000L
    private const val RINGING_LIMIT_MILLIS = 60_000L
    private const val POLL_MILLIS = 500L

    private enum class Phase { RINGING, STRIP, OPEN }

    private val handler = Handler(Looper.getMainLooper())

    private class Ringing(
        val context: Context,
        val number: Uri,
        val caller: Caller,
        val watch: CallWatch,
    ) {
        var phase = Phase.RINGING
        var view: DraggableFrame? = null
        var screenOff: BroadcastReceiver? = null
        var turned: ComponentCallbacks? = null
    }

    private var current: Ringing? = null

    fun ring(context: Context, number: Uri) {
        val caller = sampleCaller() ?: return
        // A new call replaces the card of the previous one.
        dismiss()
        val audio = context.getSystemService(AudioManager::class.java)
        val ringing = Ringing(context, number, caller, CallWatch(audio.mode))
        current = ringing
        // Already talking: start small, the other call's controls must stay free.
        if (ringing.watch.waiting) answered(ringing)
        follow(ringing)
        // The lookup of the client will come first, and by then the system has let go of the
        // service. The wait proves that the card still opens then; #189 removes it.
        handler.postDelayed({ open(ringing) }, DELAY_MILLIS)
    }

    /** A call to or from [number] is over. */
    fun ended(number: Uri) {
        // Another number is another call, such as the one hung up to take the card's caller.
        if (current?.number == number) dismiss()
    }

    private fun dismiss() {
        handler.removeCallbacksAndMessages(null)
        val ended = current ?: return
        current = null
        remove(ended)
        ended.screenOff?.let(ended.context::unregisterReceiver)
        ended.turned?.let(ended.context::unregisterComponentCallbacks)
    }

    private fun follow(ringing: Ringing) {
        val audio = ringing.context.getSystemService(AudioManager::class.java)
        when (ringing.watch.read(audio.mode)) {
            CallWatch.Event.ANSWERED -> answered(ringing)
            CallWatch.Event.ENDED -> return dismiss()
            null -> Unit
        }
        // Answering redraws, and a redraw without the permission dismisses.
        if (current !== ringing) return
        handler.postDelayed({ follow(ringing) }, POLL_MILLIS)
    }

    private val expire = Runnable { dismiss() }

    private fun answered(answered: Ringing) {
        handler.removeCallbacks(expire)
        answered.phase = when (behaviour(answered.context)) {
            AfterAnswer.STRIP -> Phase.STRIP
            AfterAnswer.FULL -> Phase.OPEN
        }
        if (answered.view != null) render(answered)
    }

    private fun open(ringing: Ringing) {
        render(ringing)
        if (current !== ringing) return
        ringing.screenOff = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val mode = context.getSystemService(AudioManager::class.java).mode
                if (ringing.watch.closesOnScreenOff(mode)) dismiss()
            }
        }.also { ringing.context.registerReceiver(it, IntentFilter(Intent.ACTION_SCREEN_OFF)) }
        // Turning the phone, the font size or the theme: draw it again.
        ringing.turned = object : ComponentCallbacks {
            override fun onConfigurationChanged(newConfig: Configuration) = render(ringing)

            @Deprecated("Deprecated in Java")
            override fun onLowMemory() = Unit
        }.also(ringing.context::registerComponentCallbacks)
        if (ringing.phase == Phase.RINGING) handler.postDelayed(expire, RINGING_LIMIT_MILLIS)
    }

    private fun remove(shown: Ringing) {
        val view = shown.view ?: return
        shown.view = null
        shown.context.getSystemService(WindowManager::class.java).removeView(view)
    }

    private fun render(shown: Ringing) {
        remove(shown)
        val context = shown.context
        // Checked at every draw: it can be taken away while the card is up.
        if (!Settings.canDrawOverlays(context)) return dismiss()
        val windows = context.getSystemService(WindowManager::class.java)
        val screen = windows.currentWindowMetrics
        val bars = screen.windowInsets.getInsetsIgnoringVisibility(
            WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
        )
        val usableHeight = screen.bounds.height() - bars.top - bars.bottom
        val density = context.resources.displayMetrics.density
        val width = minOf(screen.bounds.width() - (24 * density).toInt(), (480 * density).toInt())
        val params = overlayParams(width)
        // The strip and the card each remember their own place, upright and sideways apart: a
        // place that is clear one way can lie over the answer controls the other way.
        val wide = screen.bounds.width() > screen.bounds.height()
        val place = (if (shown.phase == Phase.STRIP) "strip_top" else "card_top") +
            if (wide) "_wide" else ""
        val preferences = preferences(context)

        lateinit var view: DraggableFrame
        val content = callerCardContent(
            context,
            shown.caller,
            strip = shown.phase == Phase.STRIP,
            onClose = ::dismiss,
            onSwitch = if (CAN_SWITCH_BEHAVIOUR) ({ switchBehaviour(shown) }) else null,
        )
        fun moveTo(top: Int) {
            params.y = CardPlace.clamp(top, usableHeight, view.height)
            windows.updateViewLayout(view, params)
        }
        view = DraggableFrame(
            content.view.context,
            scrolls = content.scrolls,
            dragStart = { params.y },
            dragTo = ::moveTo,
            dragEnd = {
                preferences.edit().putFloat(place, CardPlace.share(params.y, usableHeight)).apply()
            },
            tap = { event ->
                if (!isOn(content.close, event.rawX, event.rawY)) toggle(shown)
            },
        )
        view.addView(content.view)
        view.measure(
            MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(usableHeight, MeasureSpec.AT_MOST),
        )
        // Sideways the banner takes the upper part of the screen, so the card starts at the bottom.
        val below = wide && shown.phase != Phase.STRIP
        val share = preferences.getFloat(place, if (below) 1f else CardPlace.DEFAULT_SHARE)
        params.y = CardPlace.top(share, usableHeight, view.measuredHeight)
        windows.addView(view, params)
        shown.view = view
    }

    /** A tap opens the strip and shrinks the card again. */
    private fun toggle(shown: Ringing) {
        if (shown.phase == Phase.RINGING || behaviour(shown.context) != AfterAnswer.STRIP) return
        shown.phase = if (shown.phase == Phase.STRIP) Phase.OPEN else Phase.STRIP
        // Not from inside the touch of the view being replaced.
        handler.post { if (current === shown) render(shown) }
    }

    private fun switchBehaviour(shown: Ringing) {
        val next = behaviour(shown.context).other()
        preferences(shown.context).edit().putString("after_answer", next.name).apply()
        onBehaviourSwitched(shown.context, next)
        if (shown.phase == Phase.RINGING) return
        shown.phase = if (next == AfterAnswer.STRIP) Phase.STRIP else Phase.OPEN
        handler.post { if (current === shown) render(shown) }
    }

    private fun behaviour(context: Context) =
        AfterAnswer.of(preferences(context).getString("after_answer", null))

    private fun preferences(context: Context) =
        context.getSharedPreferences("caller_card", Context.MODE_PRIVATE)

    private fun overlayParams(width: Int) = WindowManager.LayoutParams(
        width,
        WindowManager.LayoutParams.WRAP_CONTENT,
        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
        @Suppress("DEPRECATION") // The only way to ask for the lock screen without an activity.
        (WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED),
        PixelFormat.TRANSLUCENT,
    ).apply { gravity = android.view.Gravity.TOP or android.view.Gravity.CENTER_HORIZONTAL }
}
