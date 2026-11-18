package com.caresaath.caresaath

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createPushChannels()
    }

    /**
     * Android 8+ drops notifications whose channel does not exist, so create
     * both channels eagerly at startup — before any push can arrive after login.
     * The ids must match the backend (`caresaath-default`, `caresaath-calls`).
     */
    private fun createPushChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        val alerts = NotificationChannel(
            "caresaath-default",
            "CareSaath notifications",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Booking, payment, safety and chat updates"
            enableVibration(true)
        }
        val calls = NotificationChannel(
            "caresaath-calls",
            "Incoming calls",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Ringing for incoming CareSaath calls"
            enableVibration(true)
            setSound(
                android.net.Uri.parse("android.resource://${packageName}/${R.raw.ringtone}"),
                android.media.AudioAttributes.Builder()
                    .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        manager.createNotificationChannel(alerts)
        manager.createNotificationChannel(calls)
    }
}
