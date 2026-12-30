package org.rsapps.rewizyta

import org.junit.Assert.assertEquals
import org.junit.Test

class CardPlaceTest {
    @Test
    fun `a remembered share comes back as the same place`() {
        val share = CardPlace.share(500, 2000)

        assertEquals(500, CardPlace.top(share, 2000, 600))
    }

    @Test
    fun `the card stays wholly on the screen`() {
        assertEquals(0, CardPlace.clamp(-40, 2000, 600))
        assertEquals(1400, CardPlace.clamp(1900, 2000, 600))
        // Turned: the same share of a lower screen.
        assertEquals(480, CardPlace.top(0.9f, 1080, 600))
    }

    @Test
    fun `a card taller than the screen starts at the top`() {
        assertEquals(0, CardPlace.top(0.5f, 500, 600))
    }
}
