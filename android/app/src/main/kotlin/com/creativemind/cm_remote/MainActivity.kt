package com.creativemind.cm_remote

import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "cmr/screen").setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
                        android.content.pm.PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 7)
                    }
                    val i = Intent(this, ScreenShareService::class.java)
                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
                    result.success(true)
                }
                "keepOn" -> {
                    val f = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments == true) window.addFlags(f) else window.clearFlags(f)
                    result.success(true)
                }
                "stopService" -> {
                    stopService(Intent(this, ScreenShareService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "cmr/control").setMethodCallHandler { call, result ->
            when (call.method) {
                "enabled" -> result.success(ControlService.instance != null)
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "input" -> {
                    @Suppress("UNCHECKED_CAST")
                    val e = call.arguments as? Map<String, Any?>
                    result.success(e != null && ControlService.instance?.apply(e) == true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
