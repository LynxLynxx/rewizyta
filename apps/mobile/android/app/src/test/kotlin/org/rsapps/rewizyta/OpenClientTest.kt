package org.rsapps.rewizyta

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class OpenClientTest {
    @Test
    fun `a UUID is taken`() {
        val id = "3f2b8c1e-9a4d-4e2a-b7c6-0d1e2f3a4b5c"
        assertEquals(id, clientIdFrom(id))
    }

    @Test
    fun `anything else is ignored`() {
        val id = "3f2b8c1e-9a4d-4e2a-b7c6-0d1e2f3a4b5c"
        for (value in listOf(null, "", "../more", "1-1-1-1-1", "$id/edit", "$id?x=1", " $id", "$id\n")) {
            assertNull(value, clientIdFrom(value))
        }
    }

    private val id = "3f2b8c1e-9a4d-4e2a-b7c6-0d1e2f3a4b5c"
    private val sent = mutableListOf<String>()
    private val queue = OpenQueue { sent.add(it) }

    @Test
    fun `an id waits for Dart, which gets it once`() {
        queue.offer(0, id)

        assertEquals(id, queue.take())
        assertNull(queue.take())
        assertEquals(emptyList<String>(), sent)
    }

    @Test
    fun `an id after Dart asked is sent at once`() {
        assertNull(queue.take())

        queue.offer(0, id)

        assertEquals(listOf(id), sent)
        assertNull(queue.take())
    }

    @Test
    fun `a return from the recent apps opens nothing`() {
        queue.offer(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY, id)

        assertNull(queue.take())
        assertEquals(emptyList<String>(), sent)
    }
}
