package org.rsapps.rewizyta

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

private const val EXTRA_CLIENT_ID = "clientId"

private val UUID =
    Regex("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", RegexOption.IGNORE_CASE)

/** [value] when it is a UUID. `MainActivity` is exported, so nothing else is taken from outside. */
fun clientIdFrom(value: String?) = value?.takeIf(UUID::matches)

/**
 * Takes the client a `MainActivity` intent asks for to `OpenClientRequests` in Dart, over
 * `org.rsapps.rewizyta/open_client`. It keeps the id until Dart calls `take`; after that it calls
 * `open`. Main thread only. It never logs the id.
 */
class OpenClient {
    private var channel: MethodChannel? = null

    /** Whether Dart has asked, so it now listens for `open`. */
    private var listening = false
    private var pending: String? = null

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "org.rsapps.rewizyta/open_client").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "take") return@setMethodCallHandler result.notImplemented()
                listening = true
                result.success(pending)
                pending = null
            }
        }
    }

    fun offer(intent: Intent) {
        // A return from the recent apps repeats the intent that started the task.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        // Another app's extras can fail to unpack.
        val extra = runCatching { intent.getStringExtra(EXTRA_CLIENT_ID) }.getOrNull()
        val id = clientIdFrom(extra) ?: return
        if (listening) channel?.invokeMethod("open", id) else pending = id
    }

    companion object {
        /**
         * The app's own task with its one `MainActivity`: the launcher's action and category keep a
         * later tap on the icon from adding a second one, and the flags hand the id to the one that
         * runs, closing a picker that lies over it.
         */
        fun intent(context: Context, id: String): Intent =
            Intent(context, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
                .putExtra(EXTRA_CLIENT_ID, id)
    }
}
