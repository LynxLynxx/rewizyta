package org.rsapps.rewizyta

import android.content.Context
import android.media.AudioManager
import android.os.Build

/**
 * Tells when the screened call is over, from the audio mode: it needs no permission.
 *
 * Android 12 and later only; on Android 11 nothing reports it, and the card waits for its close
 * button. The same is true of a call the phone never leaves the normal mode for.
 */
object CallEnd {
    var isOver = false
        private set
    var onOver: (() -> Unit)? = null

    private var listener: AudioManager.OnModeChangedListener? = null

    fun watch(context: Context) {
        isOver = false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val audio = context.getSystemService(AudioManager::class.java)
        var inCall = audio.mode != AudioManager.MODE_NORMAL
        listener?.let(audio::removeOnModeChangedListener)
        listener = AudioManager.OnModeChangedListener { mode ->
            if (mode != AudioManager.MODE_NORMAL) {
                inCall = true
            } else if (inCall) {
                isOver = true
                onOver?.invoke()
            }
        }.also { audio.addOnModeChangedListener(context.mainExecutor, it) }
    }
}
