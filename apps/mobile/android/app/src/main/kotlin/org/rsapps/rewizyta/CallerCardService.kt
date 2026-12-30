package org.rsapps.rewizyta

import android.os.Build
import android.telecom.Call
import android.telecom.CallScreeningService

/** Lets every call through and shows [CallerCard] over an incoming one. */
class CallerCardService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        // Answer first: the call must never wait for the card. An empty response lets it through.
        respondToCall(callDetails, CallResponse.Builder().build())

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        if (callDetails.callDirection != Call.Details.DIRECTION_INCOMING) return
        // A hidden number has none.
        val number = callDetails.handle ?: return
        if (number.schemeSpecificPart.isNullOrEmpty()) return

        CallerCard.ring(applicationContext, number)
    }
}
