package org.rsapps.rewizyta

import android.content.Context
import android.widget.Toast

/** A long press on the app's label switches [AfterAnswer], so the owner can try both. */
const val CAN_SWITCH_BEHAVIOUR = true

fun onBehaviourSwitched(context: Context, behaviour: AfterAnswer) =
    Toast.makeText(context, behaviour.name, Toast.LENGTH_SHORT).show()
