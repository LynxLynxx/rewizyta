package org.rsapps.rewizyta

import android.content.Context

/** No sample outside debug builds: the card shows nothing until #189 finds the client. */
fun sampleCaller(): Caller? = null

const val CAN_SWITCH_BEHAVIOUR = false

@Suppress("UNUSED_PARAMETER")
fun onBehaviourSwitched(context: Context, behaviour: AfterAnswer) = Unit
