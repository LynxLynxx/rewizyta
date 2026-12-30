package org.rsapps.rewizyta

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.graphics.PixelFormat
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager

/**
 * The card over a ringing phone: an overlay window as large as the card, which never takes focus,
 * so the phone's own call screen keeps every touch outside it.
 *
 * It goes with its close button, when the screen turns off, after [LIMIT_MILLIS], and when the call
 * ends. The end is read from the audio mode, which needs no permission: Android 12 and later, and
 * not with a silent ringer on a call nobody answers, hence the limit.
 */
object CallerCard {
    private const val DELAY_MILLIS = 3_000L
    private const val LIMIT_MILLIS = 60_000L

    private val handler = Handler(Looper.getMainLooper())
    private var card: View? = null
    private var watcher: AudioManager.OnModeChangedListener? = null
    private var screenOff: BroadcastReceiver? = null

    fun ring(context: Context) {
        // Sample data until #189 finds the client, so a release build shows nothing.
        if (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) return
        // A new call replaces the card of the previous one.
        dismiss(context)
        watchCall(context)
        // The lookup of the client will come first, and by then the system has let go of the
        // service. The wait proves that the card still opens then; #189 removes it.
        handler.postDelayed({ show(context) }, DELAY_MILLIS)
    }

    private fun dismiss(context: Context) {
        handler.removeCallbacksAndMessages(null)
        card?.let { context.getSystemService(WindowManager::class.java).removeView(it) }
        card = null
        screenOff?.let(context::unregisterReceiver)
        screenOff = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            watcher?.let(context.getSystemService(AudioManager::class.java)::removeOnModeChangedListener)
            watcher = null
        }
    }

    /** Watched from the ring on, so a call that ends during the wait shows no card. */
    private fun watchCall(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val audio = context.getSystemService(AudioManager::class.java)
        var inCall = audio.mode != AudioManager.MODE_NORMAL
        watcher = AudioManager.OnModeChangedListener { mode ->
            if (mode != AudioManager.MODE_NORMAL) {
                inCall = true
            } else if (inCall) {
                dismiss(context)
            }
        }.also { audio.addOnModeChangedListener(context.mainExecutor, it) }
    }

    private fun show(context: Context) {
        if (!Settings.canDrawOverlays(context)) return
        val view = callerCardView(context, SampleCaller) { dismiss(context) }
        val metrics = context.resources.displayMetrics
        val params = WindowManager.LayoutParams(
            minOf(metrics.widthPixels - (24 * metrics.density).toInt(), (480 * metrics.density).toInt()),
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            @Suppress("DEPRECATION") // The only way to ask for the lock screen without an activity.
            (WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED),
            PixelFormat.TRANSLUCENT,
        )
        // Below the phone's call banner and above the controls that answer.
        params.gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        params.y = (metrics.heightPixels * 0.21).toInt()
        context.getSystemService(WindowManager::class.java).addView(view, params)
        card = view

        screenOff = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: Context, intent: Intent) = dismiss(context)
        }.also { context.registerReceiver(it, IntentFilter(Intent.ACTION_SCREEN_OFF)) }
        handler.postDelayed({ dismiss(context) }, LIMIT_MILLIS)
    }
}
