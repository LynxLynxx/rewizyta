package org.rsapps.rewizyta

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val openClient = OpenClient()
    private val callerCardRole = CallerCardRole(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        // A restarted activity still has the intent it was first started with.
        if (savedInstanceState == null) openClient.offer(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        openClient.attach(flutterEngine.dartExecutor.binaryMessenger)
        callerCardRole.register(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        callerCardRole.onActivityResult(requestCode)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openClient.offer(intent)
    }

    // Another app can start this activity, so these embedding getters do not read its intent.
    override fun getDartEntrypointFunctionName() = "main"

    override fun getDartEntrypointArgs(): List<String>? = null

    override fun getInitialRoute(): String? = null

    override fun shouldHandleDeeplinking() = false

    override fun getCachedEngineId(): String? = null

    override fun getCachedEngineGroupId(): String? = null

    override fun shouldDestroyEngineWithHost() = true

    override fun shouldRestoreAndSaveState() = true

    override fun getBackgroundMode() = BackgroundMode.opaque
}
