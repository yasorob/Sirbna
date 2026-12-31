package com.sirbna.sirbna

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Keeps what was tapped on a home screen widget until the app asks for it,
 * which it does whenever it comes to the screen. Nothing depends on the app
 * listening at the right moment.
 */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Coming back from the recent apps is not a new tap.
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !old) note(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        note(intent)
        super.onNewIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sirbna/widgets")
            .setMethodCallHandler { call, result ->
                if (call.method == "takeTap") {
                    result.success(tapped)
                    tapped = null
                } else if (call.method == "takeShared") {
                    result.success(ShareActivity.shared)
                    ShareActivity.shared = null
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun note(intent: Intent) {
        val uri = intent.data
        if (uri?.scheme == "sirbna") tapped = uri.toString()
    }

    companion object {
        private var tapped: String? = null
    }
}
