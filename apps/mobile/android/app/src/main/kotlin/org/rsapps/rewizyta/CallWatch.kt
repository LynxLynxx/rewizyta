package org.rsapps.rewizyta

import android.media.AudioManager

/**
 * Reads the audio mode, polled from the moment the phone rings, for the answer and the end of the
 * call. It needs no permission.
 */
class CallWatch(modeAtRing: Int) {
    enum class Event { ANSWERED, ENDED }

    /** A call waiting behind another: its answer changes no mode. */
    val waiting = isTalk(modeAtRing)

    private var answered = waiting
    private var heard = false
    private var quiet = 0

    fun read(mode: Int): Event? {
        if (mode == AudioManager.MODE_NORMAL) {
            // A silent ringer is normal all along, so only a mode that was left can end a call.
            return if (heard && ++quiet >= QUIET_POLLS) Event.ENDED else null
        }
        heard = true
        quiet = 0
        if (answered || !isTalk(mode)) return null
        answered = true
        return Event.ANSWERED
    }

    /**
     * Whether a call that was heard has gone quiet in [mode]: it may be over, and only the next
     * reads can tell.
     */
    fun mayBeOver(mode: Int) = heard && mode == AudioManager.MODE_NORMAL

    /**
     * Whether the screen going off closes the card: only while the phone rings. After the answer
     * the proximity sensor turns it off at the ear. [mode] is the one now, ahead of the next read.
     */
    fun closesOnScreenOff(mode: Int) = !answered && !isTalk(mode)

    // Some networks run a phone call in the internet-call mode.
    private fun isTalk(mode: Int) =
        mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION

    private companion object {
        /** Normal twice in a row, so a passing change of mode does not close the card. */
        const val QUIET_POLLS = 2
    }
}
