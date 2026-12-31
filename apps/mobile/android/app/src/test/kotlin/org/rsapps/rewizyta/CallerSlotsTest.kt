package org.rsapps.rewizyta

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CallerSlotsTest {
    private val slots = CallerSlots<String>()

    private fun open(call: String) {
        slots.ring(call)
        slots.found(call)
    }

    @Test
    fun `a call found while looked up takes the card`() {
        assertNull(slots.ring("first"))
        assertTrue(slots.found("first"))
        assertEquals("first", slots.shown)
        assertNull(slots.lookedUp)
    }

    @Test
    fun `a call found after its end does not`() {
        slots.ring("first")
        slots.end("first")
        assertFalse(slots.found("first"))
        assertNull(slots.shown)
        assertFalse(slots.holds("first"))
    }

    @Test
    fun `a second call ends the first lookup`() {
        slots.ring("first")
        assertEquals("first", slots.ring("second"))
        assertFalse(slots.found("first"))
        assertEquals("second", slots.lookedUp)
        assertNull(slots.shown)
    }

    @Test
    fun `an open card stays while another call is looked up and when nobody is found`() {
        open("first")
        assertNull(slots.ring("second"))
        assertEquals("first", slots.shown)
        slots.end("second")
        assertEquals("first", slots.shown)
        assertNull(slots.lookedUp)
    }

    @Test
    fun `a found second call replaces the card`() {
        open("first")
        open("second")
        assertEquals("second", slots.shown)
        assertFalse(slots.holds("first"))
    }

    @Test
    fun `the end of one call leaves the other alone`() {
        open("first")
        slots.ring("second")
        slots.end("first")
        assertNull(slots.shown)
        assertEquals("second", slots.lookedUp)
        assertTrue(slots.found("second"))
    }
}
