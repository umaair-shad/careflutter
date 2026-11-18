package com.caresaath.caresaath

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val callAudioChannel = "com.caresaath/call_audio"
    private var ringPlayer: MediaPlayer? = null
    private var ringWakeLock: PowerManager.WakeLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createPushChannels()
        // A looping ringtone that behaves like a phone call. The notification
        // plays the channel sound once; this keeps ringing until answer/reject.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, callAudioChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRingtone" -> {
                        startRingtone()
                        result.success(null)
                    }
                    "stopRingtone" -> {
                        stopRingtone()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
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
            NotificationManager.IMPORTANCE_MAX,
        ).apply {
            description = "Ringing for incoming CareSaath calls"
            enableVibration(true)
            setSound(
                Uri.parse("android.resource://${packageName}/${R.raw.ringtone}"),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        manager.createNotificationChannel(alerts)
        manager.createNotificationChannel(calls)
    }

    /** Idempotent: repeated start calls never layer two players on top of each other. */
    private fun startRingtone() {
        if (ringPlayer?.isPlaying == true) return
        stopRingtone()
        try {
            val power = getSystemService(PowerManager::class.java)
            ringWakeLock = power
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "caresaath:incoming_call")
                .apply {
                    setReferenceCounted(false)
                    acquire(60_000L)
                }
            val uri = Uri.parse("android.resource://${packageName}/${R.raw.ringtone}")
            val player = MediaPlayer().apply {
                setDataSource(applicationContext, uri)
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                isLooping = true
                setVolume(1f, 1f)
                prepare()
                start()
            }
            ringPlayer = player
        } catch (e: Exception) {
            stopRingtone()
        }
    }

    private fun stopRingtone() {
        try {
            ringPlayer?.stop()
        } catch (_: Exception) {
        }
        try {
            ringPlayer?.release()
        } catch (_: Exception) {
        }
        ringPlayer = null
        try {
            ringWakeLock?.release()
        } catch (_: Exception) {
        }
        ringWakeLock = null
    }

    override fun onDestroy() {
        stopRingtone()
        super.onDestroy()
    }
}
