package com.ianzhi.flutter_nc_deck

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth（生物认证）要求宿主是 FragmentActivity，否则弹不出系统的
// 指纹/人脸验证框。其余行为与 FlutterActivity 一致。
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "deck/system"
    private var calendarChannel: DeckCalendarChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 系统日历（CalendarContract）。只有用户在设置里打开「同步到系统日历」才会用。
        calendarChannel = DeckCalendarChannel(this, flutterEngine.dartExecutor.binaryMessenger)
            .also { it.attach() }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 启动器角标各家不同，Android 这边没有可靠接口，如实回 false。
                    "setBadge" -> result.success(false)
                    "openNotificationSettings" -> {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try {
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == android.content.pm.PackageManager.PERMISSION_GRANTED }
        calendarChannel?.onPermissionResult(requestCode, granted)
    }
}
