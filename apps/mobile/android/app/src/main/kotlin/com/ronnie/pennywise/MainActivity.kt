package com.ronnie.pennywise

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// A FragmentActivity because BiometricPrompt (local_auth) needs one.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DeviceChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        SettingsChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
    }
}
