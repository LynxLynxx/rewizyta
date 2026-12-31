package org.rsapps.rewizyta

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Asks Dart who has [number], in an engine of its own without a view (`callerCard` in
 * `main.dart`). Main thread only. [done] runs at most once, in a later turn of the main loop than
 * the constructor, and never after [cancel]. The engine is always ended here, never by Dart.
 */
class CallerLookup(context: Context, number: String, done: (Caller?) -> Unit) {
    // Its own, so that nothing done to the card's callbacks can remove the time limit.
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { finish(null) }
    private var done: ((Caller?) -> Unit)? = done
    private var engine: FlutterEngine? = null

    init {
        try {
            start(context.applicationContext, number)
            handler.postDelayed(timeout, TIMEOUT_MILLIS)
        } catch (error: Throwable) {
            // An Error too, such as a missing native library: the phone must go on ringing.
            Log.w("CallerLookup", "No engine: ${error.javaClass.simpleName}")
            // Posted: the caller does not hold the lookup yet.
            handler.post(timeout)
        }
    }

    fun cancel() {
        done = null
        end()
    }

    private fun start(context: Context, number: String) {
        // Initialises the Flutter loader in a cold process and registers the plugins.
        val engine = FlutterEngine(context).also { engine = it }
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "answer") return@setMethodCallHandler result.notImplemented()
            result.success(null)
            finish((call.arguments as? Map<*, *>)?.let(::callerFrom))
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                "callerCard",
            ),
            listOf(number),
        )
    }

    private fun finish(caller: Caller?) {
        val done = done ?: return
        this.done = null
        end()
        done(caller)
    }

    private fun end() {
        // Only these: a second call must not remove the posted destroy.
        handler.removeCallbacks(timeout)
        val engine = engine ?: return
        this.engine = null
        // Not from inside its own channel call.
        handler.post { engine.destroy() }
    }

    private companion object {
        const val CHANNEL = "org.rsapps.rewizyta/caller_card"
        const val TIMEOUT_MILLIS = 10_000L
    }
}
