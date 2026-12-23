package com.ordo.ordo

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// A FragmentActivity because the system's biometric prompt needs one.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recreated by Android, it was already opened.
        if (savedInstanceState == null) widgets.onIntent(intent)
        // No picture of the user's money among the recent apps. Before
        // Android 13 that also means no screenshots.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        } else {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        widgets.onIntent(intent)
    }

    private val reminder = ReminderChannelHandler(this)
    private val widgets = WidgetChannelHandler(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NotificationChannelHandler(this).register(flutterEngine.dartExecutor.binaryMessenger)
        UpdateChannelHandler(this).register(flutterEngine.dartExecutor.binaryMessenger)
        ScreenActivity(this).register(flutterEngine.dartExecutor.binaryMessenger)
        reminder.register(flutterEngine.dartExecutor.binaryMessenger)
        widgets.register(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        reminder.onPermissionResult(requestCode)
    }
}
