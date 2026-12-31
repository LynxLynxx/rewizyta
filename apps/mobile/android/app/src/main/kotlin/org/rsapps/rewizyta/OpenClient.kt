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
 * Keeps the client's id until Dart first asks, as Dart listens only from then on; later ids go
 * to [send] at once.
 */
class OpenQueue(private val send: (String) -> Unit) {
    private var listening = false
    private var pending: String? = null

    fun offer(flags: Int, extra: String?) {
        // A return from the recent apps repeats the intent that started the task.
        if (flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val id = clientIdFrom(extra) ?: return
        if (listening) send(id) else pending = id
    }

    fun take(): String? {
        listening = true
        return pending.also { pending = null }
    }
}

/**
 * Takes the client a `MainActivity` intent asks for to `OpenClientRequests` in Dart, over
 * `org.rsapps.rewizyta/open_client`: Dart calls `take`, and `open` is called after that. Main
 * thread only. It never logs the id.
 */
class OpenClient {
    private var channel: MethodChannel? = null
    private val queue = OpenQueue { channel?.invokeMethod("open", it) }

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "org.rsapps.rewizyta/open_client").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "take") return@setMethodCallHandler result.notImplemented()
                result.success(queue.take())
            }
        }
    }

    fun offer(intent: Intent) {
        // Another app's extras can fail to unpack.
        queue.offer(intent.flags, runCatching { intent.getStringExtra(EXTRA_CLIENT_ID) }.getOrNull())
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
