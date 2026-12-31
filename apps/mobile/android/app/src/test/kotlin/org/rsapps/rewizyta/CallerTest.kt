package org.rsapps.rewizyta

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CallerTest {
    @Test
    fun `a name alone leaves every other field empty`() = assertEquals(
        Caller("Jan Kowalski", null, null, null, null, null),
        callerFrom(mapOf("name" to "Jan Kowalski")),
    )

    @Test
    fun `a full map fills every field`() = assertEquals(
        Caller(
            name = "Jan Kowalski",
            status = "overdue by 12 days",
            tag = DueTag.OVERDUE,
            equipment = "Boiler",
            lastVisit = "Last visit" to "18.12.2025",
            address = "1 Forest Street",
        ),
        callerFrom(
            mapOf(
                "name" to "Jan Kowalski",
                "status" to "overdue by 12 days",
                "tag" to "overdue",
                "equipment" to "Boiler",
                "lastVisitLabel" to "Last visit",
                "lastVisit" to "18.12.2025",
                "address" to "1 Forest Street",
            ),
        ),
    )

    @Test
    fun `no name is no card`() = assertNull(callerFrom(mapOf("address" to "1 Forest Street")))

    @Test
    fun `an unknown tag gives neither status nor tag`() = assertEquals(
        Caller("Jan Kowalski", null, null, null, null, null),
        callerFrom(mapOf("name" to "Jan Kowalski", "status" to "someday", "tag" to "never")),
    )

    @Test
    fun `S369 both keys give the button`() = assertEquals(
        "c1" to "Open",
        callerFrom(mapOf("name" to "Jan Kowalski", "clientId" to "c1", "openLabel" to "Open"))?.client,
    )

    @Test
    fun `S369 one key without the other, or none, gives no button`() {
        for (extra in listOf(mapOf("clientId" to "c1"), mapOf("openLabel" to "Open"), emptyMap())) {
            assertNull(callerFrom(mapOf("name" to "Jan Kowalski") + extra)?.client)
        }
    }
}
