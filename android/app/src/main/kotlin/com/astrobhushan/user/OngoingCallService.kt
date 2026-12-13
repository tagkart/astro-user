package com.astrobhushan.user

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Keeps a LIVE call running while the screen is off / the app is in the
 * background (same idea as WhatsApp's "Ongoing call" notification).
 *
 * Without it, when the screen turns off Android treats the app as background:
 *  - Android 11+ cuts the microphone of background apps -> the astrologer
 *    stops hearing the user after a while,
 *  - the CPU / Wi-Fi go to sleep (Doze, Wi-Fi power save) -> audio breaks,
 *  - some phones (Xiaomi, Oppo, Vivo...) kill the call engine (WebView).
 *
 * This foreground service (type microphone + phoneCall) plus a partial wake
 * lock and a Wi-Fi lock keep the call alive until the call ends.
 * Started / stopped from the "audio" MethodChannel (CallAudioChannel).
 */
class OngoingCallService : Service() {

    companion object {
        private const val TAG = "OngoingCallService"
        const val CHANNEL_ID = "ongoing_call"
        const val NOTIFICATION_ID = 1001
        private const val MAX_CALL_MS = 4L * 60 * 60 * 1000 // safety: 4 h

        @Volatile var running = false
            private set

        fun start(context: Context) {
            try {
                ContextCompat.startForegroundService(
                    context, Intent(context, OngoingCallService::class.java))
            } catch (e: Exception) {
                // e.g. ForegroundServiceStartNotAllowedException: never crash the call
                Log.w(TAG, "start failed: ${e.message}")
            }
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, OngoingCallService::class.java))
            } catch (e: Exception) {
                Log.w(TAG, "stop failed: ${e.message}")
            }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannel()
        if (!goForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        acquireLocks()
        // Not sticky: if the system kills the app, the call is over anyway
        return START_NOT_STICKY
    }

    /** Must be called within 5 s of startForegroundService(). */
    private fun goForeground(): Boolean {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return try { startForeground(NOTIFICATION_ID, notification); true }
            catch (e: Exception) { Log.w(TAG, "startForeground: ${e.message}"); false }
        }
        // Try the strongest type first, then fall back
        val types = mutableListOf<Int>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            types += ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or
                     ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL
            types += ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        }
        types += ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL
        for (t in types) {
            try {
                startForeground(NOTIFICATION_ID, notification, t)
                return true
            } catch (e: Exception) {
                Log.w(TAG, "startForeground type=$t failed: ${e.message}")
            }
        }
        return false
    }

    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_om)
            .setColor(Color.parseColor("#8B0D1A"))
            .setContentTitle("Call in progress")
            .setContentText("Astro Bhushan ji · tap to return to the call")
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setUsesChronometer(true)
            .setWhen(System.currentTimeMillis())
            .setContentIntent(open)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun acquireLocks() {
        try {
            if (wakeLock?.isHeld != true) {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "AstroBhushanUser:OngoingCall")
                    .apply { setReferenceCounted(false); acquire(MAX_CALL_MS) }
            }
        } catch (e: Exception) { Log.w(TAG, "wakeLock: ${e.message}") }
        try {
            if (wifiLock?.isHeld != true) {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                else
                    @Suppress("DEPRECATION") WifiManager.WIFI_MODE_FULL_HIGH_PERF
                wifiLock = wm.createWifiLock(mode, "AstroBhushanUser:OngoingCall")
                    .apply { setReferenceCounted(false); acquire() }
            }
        } catch (e: Exception) { Log.w(TAG, "wifiLock: ${e.message}") }
    }

    private fun releaseLocks() {
        try { if (wakeLock?.isHeld == true) wakeLock?.release() } catch (_: Exception) {}
        try { if (wifiLock?.isHeld == true) wifiLock?.release() } catch (_: Exception) {}
        wakeLock = null
        wifiLock = null
    }

    override fun onDestroy() {
        running = false
        releaseLocks()
        super.onDestroy()
    }

    /** User swiped the app away from recents during a call: release everything. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        releaseLocks()
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (mgr.getNotificationChannel(CHANNEL_ID) != null) return
        mgr.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Ongoing call", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shown while a call is live so it keeps working with the screen off"
                setShowBadge(false)
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        )
    }
}
