package com.shenepoy.hisab

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    // The system would fade the logo out and slide the app in. The first Flutter
    // frame shows the same logo in the same place, so swap them directly.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NotificationBridge.register(flutterEngine, applicationContext)
        ReceiptOcrBridge.register(flutterEngine, applicationContext)
        GalleryThumbBridge.register(flutterEngine, applicationContext)
        CameraLensesBridge.register(flutterEngine, applicationContext)
    }
}
