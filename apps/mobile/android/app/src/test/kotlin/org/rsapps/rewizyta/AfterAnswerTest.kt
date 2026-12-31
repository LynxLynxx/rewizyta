package org.rsapps.rewizyta

import org.junit.Assert.assertEquals
import org.junit.Test

class AfterAnswerTest {
    @Test
    fun `the strip is the default, also for an unknown saved value`() {
        assertEquals(AfterAnswer.STRIP, AfterAnswer.of(null))
        assertEquals(AfterAnswer.STRIP, AfterAnswer.of("BUBBLE"))
    }

    @Test
    fun `the switch goes both ways and is read back`() {
        assertEquals(AfterAnswer.FULL, AfterAnswer.STRIP.other())
        assertEquals(AfterAnswer.STRIP, AfterAnswer.of(AfterAnswer.STRIP.name))
        assertEquals(AfterAnswer.FULL, AfterAnswer.of(AfterAnswer.FULL.name))
    }
}
