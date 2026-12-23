package io.nashealth.app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Hands the buttons of the widget over to the Dart side, each press once. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** False when Android brings an old screen back: its order was already carried out. */
    private var fresh = false

    override fun onCreate(savedInstanceState: Bundle?) {
        fresh = savedInstanceState == null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.nashealth.app/widget").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") result.success(take()) else result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        fresh = true
        channel?.invokeMethod("pressed", null)
    }

    private fun take(): String? {
        val order = if (fresh) intent.action else null
        fresh = false
        return when (order) {
            NasWidget.WAKE -> "wake"
            NasWidget.SWITCH_OFF -> "switchOff"
            else -> null
        }
    }
}
