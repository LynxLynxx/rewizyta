package org.rsapps.rewizyta

import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SampleTest {
    @Test
    fun `a debug build has the sample and the switch`() {
        assertNotNull(sampleCaller())
        assertTrue(CAN_SWITCH_BEHAVIOUR)
    }
}
