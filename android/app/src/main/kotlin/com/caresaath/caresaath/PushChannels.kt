package com.caresaath.caresaath

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.media.RingtoneManager

object PushChannels {
    // Fresh id: Android notification channels are immutable, so bumping the id
    // is the only way to apply the new system-default ringtone to old installs.
    const val CALL_ID = "caresaath-calls-v3"

    /** The phone's own default ringtone, with the bundled wav as a fallback. */
    fun ringtoneUri(context: Context): Uri =
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            ?: Uri.parse("android.resource://${context.packageName}/${com.caresaath.caresaath.R.raw.ringtone}")

    /**
     * Created from Application.onCreate, not just MainActivity: an FCM push can
     * start the process while the app is killed, and the channel must already
     * exist with the correct loud ringtone before Flutter posts the call popup.
     */
    fun create(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val alerts = NotificationChannel(
            "caresaath-default",
            "CareSaath notifications",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Booking, payment, safety and chat updates"
            enableVibration(true)
        }
        val calls = NotificationChannel(
            CALL_ID,
            "Incoming calls",
            NotificationManager.IMPORTANCE_MAX,
        ).apply {
            description = "Ringing for incoming CareSaath calls"
            enableVibration(true)
            setSound(
                ringtoneUri(context),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        manager.createNotificationChannel(alerts)
        manager.createNotificationChannel(calls)
    }
}
