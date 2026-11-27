package com.caresaath.caresaath

import android.app.Activity
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import com.google.android.gms.common.api.ResolvableApiException
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.LocationSettingsRequest
import com.google.android.gms.location.Priority
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val callAudioChannel = "com.caresaath/call_audio"
    private val locationChannel = "com.caresaath/location"
    private val requestCodeCheckLocationSettings = 9001
    private var pendingLocationResult: MethodChannel.Result? = null
    private var ringPlayer: MediaPlayer? = null
    private var ringbackTone: ToneGenerator? = null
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
                    "startRingback" -> {
                        Log.d("CareSaathCall", "startRingback requested")
                        startRingback()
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
                    "needsFullScreenIntent" -> result.success(needsFullScreenIntent())
                    "isOemDevice" -> result.success(isOemDevice())
                    "canOpenAutostartSettings" ->
                        result.success(autostartIntent() != null)
                    "openAutostartSettings" -> result.success(openAutostartSettings())
                    "needsOverlayPermission" ->
                        result.success(needsOverlayPermission())
                    "ensureOverlayPermission" -> result.success(ensureOverlayPermission())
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, locationChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestLocationService" -> requestLocationService(result)
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Triggers Android's native Google Play Services "Turn on device location"
     * in-app dialog. Returns:
     *  - "enabled"     : location is already on or user tapped OK
     *  - "dismissed"   : user tapped "No thanks" / dismissed the native dialog
     *  - "unavailable" : Play Services couldn't show a resolvable dialog (fall back to Settings)
     */
    private fun requestLocationService(result: MethodChannel.Result) {
        if (pendingLocationResult != null) {
            result.success("dismissed")
            return
        }
        try {
            val locationRequest = LocationRequest.Builder(
                Priority.PRIORITY_HIGH_ACCURACY,
                10_000L,
            ).build()
            val settingsRequest = LocationSettingsRequest.Builder()
                .addLocationRequest(locationRequest)
                .setAlwaysShow(true)
                .build()
            LocationServices.getSettingsClient(this)
                .checkLocationSettings(settingsRequest)
                .addOnSuccessListener {
                    result.success("enabled")
                }
                .addOnFailureListener { exception ->
                    if (exception is ResolvableApiException) {
                        pendingLocationResult = result
                        try {
                            exception.startResolutionForResult(
                                this,
                                requestCodeCheckLocationSettings,
                            )
                        } catch (sendEx: IntentSender.SendIntentException) {
                            Log.w("CareSaathLocation", "resolution failed: ${sendEx.message}")
                            pendingLocationResult = null
                            result.success("unavailable")
                        }
                    } else {
                        Log.w("CareSaathLocation", "location settings unresolvable: ${exception.message}")
                        result.success("unavailable")
                    }
                }
        } catch (e: Exception) {
            Log.w("CareSaathLocation", "requestLocationService failed: ${e.message}")
            result.success("unavailable")
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == requestCodeCheckLocationSettings) {
            val pending = pendingLocationResult
            pendingLocationResult = null
            pending?.success(if (resultCode == Activity.RESULT_OK) "enabled" else "dismissed")
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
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

    private fun needsFullScreenIntent(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return false
        return !getSystemService(NotificationManager::class.java).canUseFullScreenIntent()
    }

    /**
     * MIUI/ColorOS/Funtouch/EMUI and friends silently kill background wakes,
     * so their auto-start and "show over other apps" toggles must always be
     * shown in setup even when no dedicated settings intent can be resolved.
     */
    private fun isOemDevice(): Boolean {
        val maker = Build.MANUFACTURER.lowercase()
        val brand = Build.BRAND.lowercase()
        val oems = listOf(
            "xiaomi", "redmi", "poco", "oppo", "realme", "vivo", "iqoo",
            "huawei", "honor", "oneplus", "meizu", "asus",
            "infinix", "tecno", "itel",
        )
        return oems.any { maker.contains(it) || brand.contains(it) }
    }

    /**
     * OEM skins (MIUI/HyperOS, ColorOS/Oplus, Funtouch/iQOO, EMUI, OnePlus,
     * Transsion XOS/HiOS) each hide their auto-start list behind different
     * components — and newer Android versions sometimes make older activities
     * non-exported (throwing SecurityException). We keep the full ordered list
     * so [openAutostartSettings] can try every resolvable candidate and always
     * fall back to the standard App Info page.
     */
    private fun autostartCandidates(): List<Intent> = listOf(
        // Xiaomi / Redmi / Poco (MIUI & HyperOS)
        Intent("miui.intent.action.AUTOSTART"),
        Intent().setComponent(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
        ),
        // Oppo / Realme / OnePlus (ColorOS 12+ / OxygenOS 12+)
        Intent().setComponent(
            ComponentName(
                "com.oplus.battery",
                "com.oplus.powermanager.fuelgaue.PowerUsageModelActivity",
            ),
        ),
        Intent("oppo.intent.action.AUTOSTART"),
        Intent().setComponent(
            ComponentName(
                "com.coloros.safecenter",
                "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.coloros.safecenter",
                "com.coloros.safecenter.startupapp.StartupAppListActivity",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.oppo.safe",
                "com.oppo.safe.permission.startup.StartupAppListActivity",
            ),
        ),
        // OnePlus legacy OxygenOS
        Intent().setComponent(
            ComponentName(
                "com.oneplus.security",
                "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity",
            ),
        ),
        // Vivo / iQOO (Funtouch / OriginOS)
        Intent().setComponent(
            ComponentName(
                "com.vivo.permissionmanager",
                "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.iqoo.secure",
                "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.iqoo.secure",
                "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity",
            ),
        ),
        // Infinix / Tecno / Itel (Transsion XOS / HiOS)
        Intent().setComponent(
            ComponentName(
                "com.transsion.phonemaster",
                "com.cyin.himgr.autostart.AutoStartActivity",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.transsion.phoenix",
                "com.cyin.himgr.autostart.AutoStartActivity",
            ),
        ),
        // Huawei / Honor (EMUI / MagicOS)
        Intent("com.huawei.systemmanager.action.STARTUP_MANAGER"),
        Intent().setComponent(
            ComponentName(
                "com.huawei.systemmanager",
                "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.huawei.systemmanager",
                "com.huawei.systemmanager.optimize.process.ProtectActivity",
            ),
        ),
        // Asus / Meizu
        Intent().setComponent(
            ComponentName(
                "com.asus.mobilemanager",
                "com.asus.mobilemanager.autostart.AutoStartActivity",
            ),
        ),
        Intent().setComponent(
            ComponentName(
                "com.meizu.safe",
                "com.meizu.safe.security.SHOW_APPSEC",
            ),
        ),
    )

    private fun autostartIntent(): Intent? {
        for (intent in autostartCandidates()) {
            val info = intent.resolveActivityInfo(packageManager, 0)
            if (info != null && info.exported) return intent
        }
        return null
    }

    private fun openAutostartSettings(): Boolean {
        for (candidate in autostartCandidates()) {
            val info = candidate.resolveActivityInfo(packageManager, 0) ?: continue
            if (!info.exported) continue
            try {
                startActivity(candidate.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
                Log.w("CareSaathCall", "autostart candidate failed (${candidate.component ?: candidate.action}): ${e.message}")
            }
        }
        // Fallback: always open the standard App Info page so the user can
        // toggle Auto-start / Battery -> Unrestricted manually.
        return try {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            true
        } catch (e: Exception) {
            Log.w("CareSaathCall", "app details fallback unavailable: ${e.message}")
            false
        }
    }

    /**
     * MIUI hides "show on lock screen" / background pop-ups behind its own
     * permission editor. Without those, Android's full-screen call intent is
     * swallowed and the phone only shows a normal notification. There is no
     * runtime dialog, so we send the user to the OEM page (or the standard
     * overlay setting as a fallback).
     */
    private fun needsOverlayPermission(): Boolean {
        return try {
            !Settings.canDrawOverlays(this)
        } catch (e: Exception) {
            Log.w("CareSaathCall", "overlay check failed: ${e.message}")
            false
        }
    }

    private fun ensureOverlayPermission(): Boolean {
        val intent = try {
            // MIUI's all-in-one permission editor also carries the lock-screen
            // toggle that earlier logcat shows MIUI denying to com.caresaath.
            Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                putExtra("extra_pkgname", packageName)
            }.takeIf { it.resolveActivity(packageManager) != null }
                ?: Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName"),
                )
        } catch (e: Exception) {
            Log.w("CareSaathCall", "overlay intent resolve failed: ${e.message}")
            Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:$packageName"),
            )
        }
        return try {
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            Log.w("CareSaathCall", "overlay settings unavailable: ${e.message}")
            false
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

    /** Soft telephone ringback ("tuuu... tuuu...") for the caller while waiting. */
    private fun startRingback() {
        if (ringbackTone != null) return
        stopRingtone()
        try {
            val tone = ToneGenerator(AudioManager.STREAM_VOICE_CALL, 75)
            tone.startTone(ToneGenerator.TONE_SUP_RINGTONE)
            ringbackTone = tone
            Log.d("CareSaathCall", "ringback tone playing")
        } catch (e: Exception) {
            Log.w("CareSaathCall", "ringback failed: ${e.message}")
            stopRingtone()
        }
    }

    private fun stopRingtone() {
        try {
            ringbackTone?.stopTone()
        } catch (_: Exception) {
        }
        try {
            ringbackTone?.release()
        } catch (_: Exception) {
        }
        ringbackTone = null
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
