package org.rsapps.rewizyta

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
}
