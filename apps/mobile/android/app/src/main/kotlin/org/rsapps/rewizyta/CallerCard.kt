package org.rsapps.rewizyta

import android.app.KeyguardManager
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
import android.os.SystemClock
import android.provider.Settings
import android.view.View.MeasureSpec
import android.view.WindowInsets
import android.view.WindowManager

/**
 * The card over a ringing phone: an overlay window as large as the card, which never takes focus,
 * so the phone's own call screen keeps every touch outside it.
 *
 * It opens when [CallerLookup] finds the client; [CallerSlots] says which call has it. It goes
 * with its close button, with a new call from a client, when the call ends and, only while the
 * phone rings, when the screen turns off. The end comes from [PostCallActivity] and from the audio
 * mode, neither of which needs a permission. A silent ringer leaves the mode normal, so should
 * Telecom stay quiet too, [RINGING_LIMIT_MILLIS] closes a card whose call was never answered.
 *
 * On an unlocked phone the card of one client has a button that opens it in the app.
 */
object CallerCard {
    private const val RINGING_LIMIT_MILLIS = 60_000L
    private const val POLL_MILLIS = 500L

    private enum class Phase { RINGING, STRIP, OPEN }

    private val handler = Handler(Looper.getMainLooper())

    private class Ringing(
        val context: Context,
        val number: Uri,
        val watch: CallWatch,
    ) {
        var lookup: CallerLookup? = null

        /** Null while the client is looked up. */
        var caller: Caller? = null
        var phase = Phase.RINGING
        var view: DraggableFrame? = null

        /** Whether the phone was locked when [view] was drawn. */
        var locked = false
        var screenOff: BroadcastReceiver? = null
        var turned: ComponentCallbacks? = null
        val expire = Runnable { end(this) }
    }

    private val slots = CallerSlots<Ringing>()

    fun ring(context: Context, number: Uri) {
        val audio = context.getSystemService(AudioManager::class.java)
        val call = Ringing(context, number, CallWatch(audio.mode))
        // An open card stays until this call's own client is found.
        slots.ring(call)?.let(::end)
        // Already talking: start small, the other call's controls must stay free.
        if (call.watch.waiting) answered(call)
        follow(call)
        call.lookup = CallerLookup(context, number.schemeSpecificPart) { found(call, it) }
    }

    /** A call to or from [number] is over. */
    fun ended(number: Uri) {
        // Another number is another call, such as the one hung up to take the card's caller.
        listOfNotNull(slots.lookedUp, slots.shown).filter { it.number == number }.forEach(::end)
    }

    private fun found(call: Ringing, caller: Caller?) {
        if (caller == null || !slots.holds(call)) return end(call)
        // The mode now, ahead of the next poll.
        val mode = call.context.getSystemService(AudioManager::class.java).mode
        // Held: a next call or follow() drops it with the call's other posts.
        if (call.watch.mayBeOver(mode)) return post(call, POLL_MILLIS) { found(call, caller) }
        val previous = slots.shown
        if (!slots.found(call)) return end(call)
        previous?.let(::end)
        // Never a quiet poll here, so reading early only brings the answer forward.
        if (call.watch.read(mode) == CallWatch.Event.ANSWERED) answered(call)
        call.caller = caller
        open(call)
    }

    private fun end(call: Ringing) {
        slots.end(call)
        handler.removeCallbacksAndMessages(call)
        call.lookup?.cancel()
        remove(call)
        call.screenOff?.let(call.context::unregisterReceiver)
        call.screenOff = null
        call.turned?.let(call.context::unregisterComponentCallbacks)
        call.turned = null
    }

    /** Under the call's own token, so that ending one call does not stop following the other. */
    private fun post(call: Ringing, delay: Long, action: Runnable) {
        handler.postAtTime(action, call, SystemClock.uptimeMillis() + delay)
    }

    private fun follow(call: Ringing) {
        val audio = call.context.getSystemService(AudioManager::class.java)
        when (call.watch.read(audio.mode)) {
            CallWatch.Event.ANSWERED -> answered(call)
            CallWatch.Event.ENDED -> return end(call)
            null -> Unit
        }
        // Locking has no broadcast of its own, so it is watched with the call.
        if (call.view != null && call.caller?.client != null && isLocked(call.context) != call.locked) {
            render(call)
        }
        // Answering or locking redraws, and a redraw without the permission ends the call.
        if (!slots.holds(call)) return
        post(call, POLL_MILLIS) { follow(call) }
    }

    private fun answered(answered: Ringing) {
        handler.removeCallbacks(answered.expire)
        answered.phase = when (behaviour(answered.context)) {
            AfterAnswer.STRIP -> Phase.STRIP
            AfterAnswer.FULL -> Phase.OPEN
        }
        if (answered.view != null) render(answered)
    }

    private fun open(call: Ringing) {
        render(call)
        if (!slots.holds(call)) return
        call.screenOff = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val mode = context.getSystemService(AudioManager::class.java).mode
                if (call.watch.closesOnScreenOff(mode)) end(call)
            }
        }.also { call.context.registerReceiver(it, IntentFilter(Intent.ACTION_SCREEN_OFF)) }
        // Turning the phone, the font size or the theme: draw it again.
        call.turned = object : ComponentCallbacks {
            override fun onConfigurationChanged(newConfig: Configuration) = render(call)

            @Deprecated("Deprecated in Java")
            override fun onLowMemory() = Unit
        }.also(call.context::registerComponentCallbacks)
        if (call.phase == Phase.RINGING) post(call, RINGING_LIMIT_MILLIS, call.expire)
    }

    private fun remove(shown: Ringing) {
        val view = shown.view ?: return
        shown.view = null
        shown.context.getSystemService(WindowManager::class.java).removeView(view)
    }

    private fun render(shown: Ringing) {
        // A touch queued before the window went can still ask for a redraw after the end.
        if (slots.shown !== shown) return
        val caller = shown.caller ?: return
        remove(shown)
        val context = shown.context
        // Checked at every draw: it can be taken away while the card is up.
        if (!Settings.canDrawOverlays(context)) return end(shown)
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

        shown.locked = isLocked(context)
        val client = caller.client?.takeUnless { shown.locked }
        lateinit var view: DraggableFrame
        val content = callerCardContent(
            context,
            caller,
            strip = shown.phase == Phase.STRIP,
            onClose = { end(shown) },
            onSwitch = if (CAN_SWITCH_BEHAVIOUR) ({ switchBehaviour(shown) }) else null,
            onOpen = client?.let { (id, _) -> { openClient(shown, id) } },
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
                // A tap on a button is not also a tap on the card.
                val onButton = listOfNotNull(content.close, content.open)
                    .any { isOn(it, event.rawX, event.rawY) }
                if (!onButton) toggle(shown)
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
        // Building the card takes long enough for the caller to hang up: look once more.
        val mode = context.getSystemService(AudioManager::class.java).mode
        if (shown.watch.mayBeOver(mode)) return post(shown, POLL_MILLIS) { render(shown) }
        windows.addView(view, params)
        shown.view = view
    }

    private fun openClient(shown: Ringing, id: String) {
        // The phone can have locked since the card was drawn.
        if (slots.shown !== shown || isLocked(shown.context)) return
        // In this order: Android 15 lets an app start a screen from the background only while its
        // overlay is visible.
        shown.context.startActivity(OpenClient.intent(shown.context, id))
        end(shown)
    }

    private fun isLocked(context: Context) =
        context.getSystemService(KeyguardManager::class.java).isKeyguardLocked

    /** A tap opens the strip and shrinks the card again. */
    private fun toggle(shown: Ringing) {
        if (shown.phase == Phase.RINGING || behaviour(shown.context) != AfterAnswer.STRIP) return
        shown.phase = if (shown.phase == Phase.STRIP) Phase.OPEN else Phase.STRIP
        // Not from inside the touch of the view being replaced.
        post(shown, 0) { render(shown) }
    }

    private fun switchBehaviour(shown: Ringing) {
        val next = behaviour(shown.context).other()
        preferences(shown.context).edit().putString("after_answer", next.name).apply()
        onBehaviourSwitched(shown.context, next)
        if (shown.phase == Phase.RINGING) return
        shown.phase = if (next == AfterAnswer.STRIP) Phase.STRIP else Phase.OPEN
        post(shown, 0) { render(shown) }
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
