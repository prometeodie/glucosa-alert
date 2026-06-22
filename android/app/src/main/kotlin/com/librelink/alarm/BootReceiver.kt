package com.librelink.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build

/**
 * BroadcastReceiver que se ejecuta cuando el dispositivo termina de arrancar.
 * Reactiva la vigilancia si estaba activa antes del reinicio.
 */
class BootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || 
            intent.action == "android.intent.action.QUICKBOOT_POWERON" ||
            intent.action == "com.htc.intent.action.QUICKBOOT_POWERON") {
            
            // Leer SharedPreferences para ver si la vigilancia estaba activa
            val prefs: SharedPreferences = context.getSharedPreferences(
                "FlutterSharedPreferences", 
                Context.MODE_PRIVATE
            )
            
            // La clave en Flutter se guarda como "flutter.watch_enabled"
            val watchEnabled = prefs.getBoolean("flutter.watch_enabled", false)
            
            if (watchEnabled) {
                // Iniciar el servicio de foreground para mantener la vigilancia activa
                val serviceIntent = Intent(context, WatchForegroundService::class.java).apply {
                    action = WatchForegroundService.ACTION_START
                }
                
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(serviceIntent)
                } else {
                    context.startService(serviceIntent)
                }
            }
        }
    }
}
