package com.ronnie.pennywise

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Android side of `lib/platform/system_settings.dart`. */
object SettingsChannel {
    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "pennywise/settings").setMethodCallHandler { call, result ->
            when (call.method) {
                "openNotificationSettings" -> {
                    // API 26 and later, which is the minimum of the app.
                    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                    try {
                        activity.startActivity(intent)
                        result.success(null)
                    } catch (e: ActivityNotFoundException) {
                        result.error("unavailable", "No settings screen", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
