package org.rsapps.rewizyta

import android.content.Context
import android.widget.Toast

/** Debug builds only, until #189 finds the client: invented, like supabase/seed.sql. */
fun sampleCaller(): Caller? = Caller(
    name = "Małgorzata Lewandowska",
    status = "po terminie 12 dni",
    tag = DueTag.OVERDUE,
    equipment = "Kocioł kondensacyjny, komin spalinowy",
    lastVisit = "Ostatnia wizyta" to "18.12.2025",
    address = "ul. Leśna 21, Zabierzów",
)

/** A long press on the app's label switches [AfterAnswer], so the owner can try both. */
const val CAN_SWITCH_BEHAVIOUR = true

fun onBehaviourSwitched(context: Context, behaviour: AfterAnswer) =
    Toast.makeText(context, behaviour.name, Toast.LENGTH_SHORT).show()
