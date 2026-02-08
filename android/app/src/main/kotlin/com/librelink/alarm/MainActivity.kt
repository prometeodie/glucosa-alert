package com.librelink.alarm

import android.content.Intent
import android.os.Build
import android.os.Bundle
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
