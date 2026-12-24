package com.example.hisabh

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import org.json.JSONArray
import org.json.JSONObject

/**
 * Queues incoming SMS so the Dart side can look for spending in them.
 *
 * This receiver deliberately understands nothing about banks. It appends the
 * raw message to a queue and stops there; every decision about what counts as
 * a transaction lives in Dart, where it can be tested without a device.
 *
 * It writes into the same SharedPreferences file the shared_preferences plugin
 * reads, so a message that arrives while the app is closed is simply waiting
 * in the queue the next time the app loads.
 */
class SmsReceiver : BroadcastReceiver() {

    companion object {
        // Must match Store._kSmsQueue, with the prefix the plugin adds.
        private const val KEY = "flutter.hisabh.smsQueue.v1"
        private const val PREFS = "FlutterSharedPreferences"

        // A queue this long means nobody has opened the app in a very long
        // time. Dropping the oldest beats growing without limit.
        private const val MAX_QUEUED = 200

        private val lock = Any()
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return

        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        if (messages.isEmpty()) return

        // A long SMS arrives split into parts that must be stitched back
        // together, or an amount can land in one part and its date in another.
        val bySender = LinkedHashMap<String, StringBuilder>()
        var receivedAt = System.currentTimeMillis()
        for (message in messages) {
            val sender = message.displayOriginatingAddress ?: ""
            bySender.getOrPut(sender) { StringBuilder() }
                .append(message.displayMessageBody ?: "")
            receivedAt = message.timestampMillis
        }

        val iso = java.text.SimpleDateFormat(
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            java.util.Locale.US
        ).format(java.util.Date(receivedAt))

        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val queue = try {
                JSONArray(prefs.getString(KEY, "[]") ?: "[]")
            } catch (e: Exception) {
                JSONArray()
            }
            for ((sender, body) in bySender) {
                queue.put(
                    JSONObject()
                        .put("sender", sender)
                        .put("body", body.toString())
                        .put("receivedAt", iso)
                )
            }
            val trimmed = if (queue.length() > MAX_QUEUED) {
                JSONArray().also { out ->
                    for (i in queue.length() - MAX_QUEUED until queue.length()) {
                        out.put(queue.get(i))
                    }
                }
            } else {
                queue
            }
            prefs.edit().putString(KEY, trimmed.toString()).commit()
        }
    }
}
