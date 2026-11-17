package com.caresaath.caresaath

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createPushChannel()
    }

    /**
     * The backend sends FCM on this exact channel id (`caresaath-default`).
     * Android 8+ drops notifications whose channel does not exist, so create
     * it eagerly at startup — before any push can arrive after login.
     */
    private fun createPushChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "caresaath-default",
            "CareSaath notifications",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Booking, payment, safety and chat updates"
            enableVibration(true)
        }
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }
}
