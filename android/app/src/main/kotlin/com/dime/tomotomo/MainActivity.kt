package com.dime.tomotomo

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Same channel as iOS, which also offers Apple Intelligence. Android
        // only answers `memory`, so the app can recommend a model that fits.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tomotomo/apple_intelligence",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "memory" -> {
                    val info = ActivityManager.MemoryInfo()
                    (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
                        .getMemoryInfo(info)
                    result.success(info.totalMem)
                }
                "status" -> result.success("unsupportedPlatform")
                else -> result.notImplemented()
            }
        }
    }
}
