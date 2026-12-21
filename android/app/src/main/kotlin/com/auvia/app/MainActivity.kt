package com.auvia.app

import android.app.UiModeManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "auvia/appearance")
            .setMethodCallHandler { call, result ->
                if (call.method != "setLight") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    getSystemService(UiModeManager::class.java).setApplicationNightMode(
                        if (call.arguments == true) UiModeManager.MODE_NIGHT_NO
                        else UiModeManager.MODE_NIGHT_YES
                    )
                }
                result.success(null)
            }
    }
}
