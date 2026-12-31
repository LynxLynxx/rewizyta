package org.rsapps.rewizyta

import android.media.AudioManager.MODE_IN_CALL as TALK
import android.media.AudioManager.MODE_IN_COMMUNICATION as VOIP
import android.media.AudioManager.MODE_NORMAL as NORMAL
import android.media.AudioManager.MODE_RINGTONE as RING
import org.junit.Assert.assertEquals
import org.junit.Test
import org.rsapps.rewizyta.CallWatch.Event.ANSWERED
import org.rsapps.rewizyta.CallWatch.Event.ENDED

class CallWatchTest {
    private fun events(modeAtRing: Int, vararg modes: Int) =
        CallWatch(modeAtRing).let { watch -> modes.map(watch::read) }

    @Test
    fun answeredOnceAndEndedByTheSecondNormal() = assertEquals(
        listOf(null, ANSWERED, null, null, ENDED),
        events(RING, RING, TALK, TALK, NORMAL, NORMAL),
    )

    @Test
    fun internetCallModeIsAnAnswerToo() =
        assertEquals(listOf(ANSWERED), events(RING, VOIP))

    @Test
    fun onePassingNormalEndsNothing() =
        assertEquals(listOf(ANSWERED, null, null), events(RING, TALK, NORMAL, TALK))

    @Test
    fun silentRingerIsNotAnEnd() =
        assertEquals(listOf(null, null, null), events(NORMAL, NORMAL, NORMAL, NORMAL))

    @Test
    fun screenOffClosesTheCardOnlyWhileThePhoneRings() {
        val watch = CallWatch(RING)
        assertEquals(true, watch.closesOnScreenOff(RING))
        // Answered, and the screen is off before the next read.
        assertEquals(false, watch.closesOnScreenOff(TALK))
        watch.read(TALK)
        assertEquals(false, watch.closesOnScreenOff(NORMAL))
        assertEquals(false, CallWatch(TALK).closesOnScreenOff(TALK))
        assertEquals(true, CallWatch(NORMAL).closesOnScreenOff(NORMAL))
    }

    @Test
    fun mayBeOverOnlyOnceAHeardCallIsQuiet() {
        val watch = CallWatch(NORMAL)
        assertEquals(false, watch.mayBeOver(NORMAL))
        watch.read(RING)
        assertEquals(false, watch.mayBeOver(RING))
        assertEquals(false, watch.mayBeOver(TALK))
        assertEquals(true, watch.mayBeOver(NORMAL))
        // Asking counts no quiet poll.
        assertEquals(null, watch.read(NORMAL))
        assertEquals(ENDED, watch.read(NORMAL))
    }

    @Test
    fun callWaitingHasNoAnswerToHear() {
        assertEquals(true, CallWatch(TALK).waiting)
        assertEquals(listOf(null, null, ENDED), events(TALK, TALK, NORMAL, NORMAL))
    }
}
