package com.librelink.alarm

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "com.librelink.alarm/watch"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "startForegroundWatch" -> {
                    startWatchService()
                    result.success(null)
                }
                "stopForegroundWatch" -> {
                    stopWatchService()
                    result.success(null)
                }
                "wakeScreenForAlarm" -> {
                    window.addFlags(
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startWatchService() {
        val intent = Intent(this, WatchForegroundService::class.java).apply {
            action = WatchForegroundService.ACTION_START
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    private fun stopForegroundService() {
        val intent = Intent(this, WatchForegroundService::class.java).apply {
            action = WatchForegroundService.ACTION_STOP
        }
        startService(intent)
    }

    private fun stopWatchService() = stopForegroundService()
}
