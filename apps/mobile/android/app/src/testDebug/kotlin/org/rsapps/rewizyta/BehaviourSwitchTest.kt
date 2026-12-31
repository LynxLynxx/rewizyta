package org.rsapps.rewizyta

import org.junit.Assert.assertTrue
import org.junit.Test

class BehaviourSwitchTest {
    @Test
    fun `a debug build has the switch`() = assertTrue(CAN_SWITCH_BEHAVIOUR)
}
