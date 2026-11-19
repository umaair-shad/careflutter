package com.caresaath.caresaath

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import org.json.JSONObject

/**
 * Belt-and-braces call wake-up. The plugin receiver starts the Dart background
 * isolate, which posts the full-screen-intent notification. This receiver ALSO
 * launches the call activity directly on the high-priority FCM broadcast, so an
 * emergency call opens the call screen instead of being mistaken for a message.
 */
class CallWakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Log.d("CareSaathCall", "wake receiver action=${intent.action}")
        val extras = intent.extras ?: return
        val data = stringData(extras)
        if (!isIncomingCall(data)) return

        val payload = payload(data)
        val callId = data["callId"] ?: data["notificationId"]
            ?: payload?.optString("callId")?.takeIf { it.isNotEmpty() }
        if (callId.isNullOrEmpty()) return
        val visitId = data["visitId"] ?: payload?.optString("visitId")?.takeIf { it.isNotEmpty() }

        Log.d("CareSaathCall", "waking call screen for $callId")
        val launch = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("incomingCallId", callId)
            putExtra("incomingVisitId", visitId ?: "")
        }
        try {
            context.startActivity(launch)
        } catch (e: Exception) {
            Log.w("CareSaathCall", "activity wake failed: ${e.message}")
        }
    }

    /** FCM data keys arrive as string extras on the C2DM broadcast. */
    private fun stringData(extras: Bundle): Map<String, String> {
        val result = mutableMapOf<String, String>()
        for (key in extras.keySet()) {
            val value = extras.get(key)
            if (value is String) result[key] = value
        }
        return result
    }

    private fun isIncomingCall(data: Map<String, String>): Boolean {
        if (data["event"] == "call.incoming" || data["call"] == "true") return true
        return payload(data)?.optString("event") == "call.incoming"
    }

    private fun payload(data: Map<String, String>): JSONObject? {
        val raw = data["payload"] ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }
}
