package org.rsapps.rewizyta

import android.app.Activity
import android.net.Uri
import android.os.Bundle
import android.telecom.TelecomManager

/**
 * Closes the caller card of the call that ended. Telecom starts it after every call of the phone;
 * it is invisible and finishes before it is shown.
 */
class PostCallActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        @Suppress("DEPRECATION") // The typed one is Android 13.
        intent.getParcelableExtra<Uri>(TelecomManager.EXTRA_HANDLE)?.let(CallerCard::ended)
        finish()
    }
}
