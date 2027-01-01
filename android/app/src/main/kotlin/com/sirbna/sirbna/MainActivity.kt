package com.sirbna.sirbna

import android.content.Intent
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Keeps what was tapped on a home screen widget until the app asks for it,
 * which it does whenever it comes to the screen. Nothing depends on the app
 * listening at the right moment.
 */
class MainActivity : FlutterActivity() {
    private var widgets: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Coming back from the recent apps is not a new tap.
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !old) note(intent)
        super.onCreate(savedInstanceState)
        newest = this
        Log.i("Sirbna", "window ${hashCode()} opens, again: ${savedInstanceState != null}")
    }

    override fun onNewIntent(intent: Intent) {
        note(intent)
        super.onNewIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val taps = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sirbna/widgets")
        widgets = taps
        taps.setMethodCallHandler { call, result ->
                if (call.method == "takeTap") {
                    result.success(tapped)
                    tapped = null
                } else if (call.method == "giveBack") {
                    if (tapped == null) tapped = call.arguments as? String
                    newest?.takeIf { it !== this }?.widgets?.invokeMethod("tapped", null)
                    result.success(null)
                } else if (call.method == "takeShared") {
                    result.success(if (isFinishing) null else ShareActivity.shared)
                    if (!isFinishing) ShareActivity.shared = null
                } else {
                    result.notImplemented()
                }
            }
        val calls = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sirbna/call")
        CallService.channel = calls
        calls.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> try {
                    CallService.show(
                        this,
                        CallService.Call(
                            call.argument<String>("name") ?: "",
                            call.argument<String>("line") ?: "",
                            call.argument<String>("end") ?: "",
                            call.argument<String>("channel") ?: "",
                            call.argument<Number>("since")?.toLong() ?: 0L,
                        ),
                    )
                    result.success(null)
                } catch (e: RuntimeException) {
                    result.error("not_now", e.message, null)
                }
                "hide" -> {
                    CallService.hide(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Leaving the app during a call must not close it. */
    override fun popSystemNavigator(): Boolean {
        if (CallService.isOn) {
            moveTaskToBack(true)
            return true
        }
        return super.popSystemNavigator()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        widgets = null
        CallService.channel = null
        CallService.hide(this)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun note(intent: Intent) {
        val uri = intent.data
        if (uri?.scheme == "sirbna") {
            tapped = uri.toString()
            Log.i("Sirbna", "tapped ${uri.host}")
            widgets?.invokeMethod("tapped", null)
        }
    }

    override fun onDestroy() {
        Log.i("Sirbna", "window ${hashCode()} closes")
        if (newest === this) newest = null
        super.onDestroy()
    }

    companion object {
        private var tapped: String? = null
        private var newest: MainActivity? = null
    }
}
