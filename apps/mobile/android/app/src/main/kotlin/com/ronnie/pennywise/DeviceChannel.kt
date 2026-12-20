package com.ronnie.pennywise

import android.app.Activity
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Android side of `lib/platform/device_window.dart`. */
object DeviceChannel {
    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "pennywise/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    // Also blanks the recent-apps thumbnail.
                    if (call.arguments == true) {
                        activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                "elapsedRealtime" -> result.success(SystemClock.elapsedRealtime())
                else -> result.notImplemented()
            }
        }
    }
}
