package com.example.hisabh

import android.Manifest
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "hisabh/sms"
        private const val REQUEST_CODE = 4711
        private val PERMISSIONS = arrayOf(
            Manifest.permission.RECEIVE_SMS,
            Manifest.permission.READ_SMS
        )

        /** Never read further back than this on a first scan. */
        private const val MAX_LOOKBACK_MS = 7L * 24 * 60 * 60 * 1000
    }

    /** Held while the OS dialog is up, answered in onRequestPermissionsResult. */
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(granted())

            "requestPermission" -> {
                if (granted()) {
                    result.success(true)
                    return
                }
                // Two dialogs at once would leave the first Result never
                // answered, which hangs the Dart future forever.
                if (pending != null) {
                    result.success(false)
                    return
                }
                pending = result
                ActivityCompat.requestPermissions(this, PERMISSIONS, REQUEST_CODE)
            }

            // True once the user has denied twice: Android stops showing the
            // dialog at all, so the app has to send them to Settings instead.
            "isPermanentlyDenied" -> result.success(
                !granted() &&
                    !ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.RECEIVE_SMS
                    ) && hasAsked()
            )

            // Everything in the inbox since `since`, so a message that landed
            // while the app was killed is still found when it next opens.
            "readInbox" -> {
                if (!granted()) {
                    result.success(emptyList<Map<String, Any>>())
                    return
                }
                val asked = (call.argument<Number>("since"))?.toLong() ?: 0L
                val floor = System.currentTimeMillis() - MAX_LOOKBACK_MS
                result.success(readInbox(maxOf(asked, floor)))
            }

            "openSettings" -> {
                startActivity(
                    android.content.Intent(
                        android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.parse("package:$packageName")
                    )
                )
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    private fun granted() = PERMISSIONS.all {
        ContextCompat.checkSelfPermission(this, it) ==
            PackageManager.PERMISSION_GRANTED
    }

    /**
     * Reads inbox messages newer than [since].
     *
     * Only address, body and date are projected, and only from the inbox —
     * nothing sent, and no threads or contacts. Parsing stays in Dart, so this
     * hands back the raw text exactly as the receiver does.
     */
    private fun readInbox(since: Long): List<Map<String, Any>> {
        val out = ArrayList<Map<String, Any>>()
        val iso = java.text.SimpleDateFormat(
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            java.util.Locale.US
        )
        try {
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                arrayOf(
                    Telephony.Sms.ADDRESS,
                    Telephony.Sms.BODY,
                    Telephony.Sms.DATE
                ),
                "${Telephony.Sms.DATE} > ?",
                arrayOf(since.toString()),
                "${Telephony.Sms.DATE} ASC"
            )?.use { cursor ->
                val address = cursor.getColumnIndex(Telephony.Sms.ADDRESS)
                val body = cursor.getColumnIndex(Telephony.Sms.BODY)
                val date = cursor.getColumnIndex(Telephony.Sms.DATE)
                while (cursor.moveToNext()) {
                    val at = if (date >= 0) cursor.getLong(date) else 0L
                    out.add(
                        mapOf(
                            "sender" to (if (address >= 0) cursor.getString(address) else "") .orEmpty(),
                            "body" to (if (body >= 0) cursor.getString(body) else "").orEmpty(),
                            "receivedAt" to iso.format(java.util.Date(at)),
                            "at" to at
                        )
                    )
                }
            }
        } catch (e: Exception) {
            // A locked or unavailable provider is not worth failing the call
            // over; the live receiver still covers new messages.
            android.util.Log.w("Hisabh", "inbox read failed: ${e.message}")
        }
        return out
    }

    /**
     * shouldShowRequestPermissionRationale is also false before the very first
     * ask, so without this the app would call a fresh install "permanently
     * denied" and send the user to Settings for nothing.
     */
    private fun hasAsked() =
        getSharedPreferences("hisabh.native", MODE_PRIVATE)
            .getBoolean("askedSms", false)

    private fun markAsked() =
        getSharedPreferences("hisabh.native", MODE_PRIVATE)
            .edit().putBoolean("askedSms", true).apply()

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_CODE) return
        markAsked()
        val ok = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending?.success(ok)
        pending = null
    }
}
