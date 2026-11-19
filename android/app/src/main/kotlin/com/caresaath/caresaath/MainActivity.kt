package com.caresaath.caresaath

import android.app.NotificationManager
import android.content.Intent
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val callAudioChannel = "com.caresaath/call_audio"
    private var ringPlayer: MediaPlayer? = null
    private var ringWakeLock: PowerManager.WakeLock? = null
    private var previousRingVolume: Int? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PushChannels.create(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, callAudioChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRingtone" -> {
                        Log.d("CareSaathCall", "startRingtone requested")
                        startRingtone()
                        result.success(null)
                    }
                    "stopRingtone" -> {
                        Log.d("CareSaathCall", "stopRingtone requested")
                        stopRingtone()
                        result.success(null)
                    }
                    // Android 14+ requires this permission for call-style
                    // full-screen intents on non-dialer apps.
                    "ensureFullScreenIntent" -> {
                        ensureFullScreenIntent()
                        result.success(null)
                    }
                    "consumeIncomingCallExtras" -> {
                        val id = intent.getStringExtra("incomingCallId")
                        if (id.isNullOrEmpty()) {
                            result.success(null)
                        } else {
                            val extras = mapOf(
                                "callId" to id,
                                "visitId" to (intent.getStringExtra("incomingVisitId") ?: ""),
                            )
                            intent.removeExtra("incomingCallId")
                            intent.removeExtra("incomingVisitId")
                            result.success(extras)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun ensureFullScreenIntent() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.canUseFullScreenIntent()) return
        try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                    .setData(Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        } catch (e: Exception) {
            Log.w("CareSaathCall", "full-screen intent settings unavailable: ${e.message}")
        }
    }

    /** Idempotent: repeated start calls never layer two players on top of each other. */
    private fun startRingtone() {
        if (ringPlayer?.isPlaying == true) return
        stopRingtone()
        try {
            val audio = getSystemService(AudioManager::class.java)
            previousRingVolume = audio.getStreamVolume(AudioManager.STREAM_RING)
            // Emergency calls must be audible even if the ringer was left low.
            audio.setStreamVolume(
                AudioManager.STREAM_RING,
                audio.getStreamMaxVolume(AudioManager.STREAM_RING),
                0,
            )
            val power = getSystemService(PowerManager::class.java)
            ringWakeLock = power
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "caresaath:incoming_call")
                .apply {
                    setReferenceCounted(false)
                    acquire(70_000L)
                }
            val player = MediaPlayer().apply {
                setDataSource(applicationContext, PushChannels.ringtoneUri(applicationContext))
                setAudioAttributes(
                    android.media.AudioAttributes.Builder()
                        .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                isLooping = true
                setVolume(1f, 1f)
                prepare()
                start()
            }
            ringPlayer = player
            Log.d("CareSaathCall", "ringtone playing (system default)")
        } catch (e: Exception) {
            Log.w("CareSaathCall", "ringtone failed: ${e.message}")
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
        previousRingVolume?.let { volume ->
            try {
                getSystemService(AudioManager::class.java)
                    .setStreamVolume(AudioManager.STREAM_RING, volume, 0)
            } catch (_: Exception) {
            }
        }
        previousRingVolume = null
    }

    override fun onDestroy() {
        stopRingtone()
        super.onDestroy()
    }
}
