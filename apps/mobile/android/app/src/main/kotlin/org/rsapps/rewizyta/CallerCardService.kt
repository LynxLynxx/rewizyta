package org.rsapps.rewizyta

import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telecom.Call
import android.telecom.CallScreeningService

/** Lets every call through and opens [CallerCardActivity] over an incoming one. */
class CallerCardService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        // Answer first: the call must never wait for the card. An empty response lets it through.
        respondToCall(callDetails, CallResponse.Builder().build())

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        if (callDetails.callDirection != Call.Details.DIRECTION_INCOMING) return
        // A hidden number has none.
        if (callDetails.handle?.schemeSpecificPart.isNullOrEmpty()) return

        val context = applicationContext
        // Watched from here, so a call that ends during the wait opens no card.
        CallEnd.watch(context)
        // The lookup of the client will come first, and by then the system has let go of this
        // service. The wait proves that the card still opens then; #189 removes it.
        Handler(Looper.getMainLooper()).postDelayed({
            if (CallEnd.isOver) return@postDelayed
            // CLEAR_TASK: a new call replaces the card of the previous one.
            context.startActivity(
                Intent(context, CallerCardActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
            )
        }, CARD_DELAY_MILLIS)
    }

    private companion object {
        const val CARD_DELAY_MILLIS = 3_000L
    }
}
