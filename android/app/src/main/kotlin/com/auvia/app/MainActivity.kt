package com.auvia.app

import android.app.ActivityManager
import android.app.UiModeManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "auvia/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "canRunAi") result.success(canRunAi()) else result.notImplemented()
            }
    }

    private fun canRunAi(): Boolean {
        val memory = ActivityManager.MemoryInfo()
        getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            memory.totalMem >= MIN_AI_MEMORY
    }

    private companion object {
        const val MIN_AI_MEMORY = 3_500_000_000L
    }
}
