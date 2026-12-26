package io.nashealth.app

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onStart() {
        super.onStart()
        if (!NasOrder.running) NasWidget.buttons(this)
    }
}
