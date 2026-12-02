package com.astrobhushan.user

import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.RingtoneManager
import android.os.*
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import androidx.core.graphics.drawable.IconCompat

/**
 * Foreground Service that:
 *  - Starts an ongoing call notification (CallStyle on Android 12+)
 *  - Plays the system ringtone
 *  - Vibrates
 *  - Launches CallInvitationActivity via fullScreenIntent
 *
 * Required for Android 14+ fullScreenIntent eligibility.
 */
class CallForegroundService : Service() {

    companion object {
        const val CHANNEL_ID       = "incoming_calls"
        const val NOTIFICATION_ID  = 999
        const val ACTION_START     = "START_CALL"
        const val ACTION_STOP      = "STOP_CALL"
        const val ACTION_ACCEPT    = "ACCEPT_CALL"
        const val ACTION_DECLINE   = "DECLINE_CALL"

        const val EXTRA_CALLER_NAME = "caller_name"
        const val EXTRA_USER_CODE   = "user_code"
        const val EXTRA_REQUEST_ID  = "request_id"
        const val EXTRA_CHANNEL     = "channel"
        const val EXTRA_KIND        = "kind"

        fun startIntent(context: Context, data: Map<String, String>): Intent =
            Intent(context, CallForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_CALLER_NAME, data["caller_name"] ?: "")
                putExtra(EXTRA_USER_CODE,   data["user_code"]   ?: "")
                putExtra(EXTRA_REQUEST_ID,  data["request_id"]  ?: "")
                putExtra(EXTRA_CHANNEL,     data["channel"]     ?: "")
                putExtra(EXTRA_KIND,        data["kind"]        ?: "audio")
            }
    }

    private var ringtone: android.media.Ringtone? = null
    private var vibrator: Vibrator?                = null
    private var vibratorManager: VibratorManager? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val callerName = intent.getStringExtra(EXTRA_CALLER_NAME) ?: "Unknown"
                val userCode   = intent.getStringExtra(EXTRA_USER_CODE)   ?: ""
                val requestId  = intent.getStringExtra(EXTRA_REQUEST_ID)  ?: ""
                val channel    = intent.getStringExtra(EXTRA_CHANNEL)     ?: ""
                val kind       = intent.getStringExtra(EXTRA_KIND)        ?: "audio"
                startCallNotification(callerName, userCode, requestId, channel, kind)
                startRingtone()
                startVibration()
            }
            ACTION_STOP, ACTION_ACCEPT, ACTION_DECLINE -> {
                stopRingtoneAndVibration()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
        return START_STICKY
    }

    // ── Notification ──────────────────────────────────────────────────────────

    private fun startCallNotification(
        callerName: String,
        userCode:   String,
        requestId:  String,
        channel:    String,
        kind:       String
    ) {
        val ctx = this

        // Full-screen intent → opens CallInvitationActivity over lock screen
        val fullScreenIntent = PendingIntent.getActivity(
            ctx, 0,
            CallInvitationActivity.createIntent(ctx, callerName, userCode, requestId, channel, kind),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Accept action
        val acceptIntent = PendingIntent.getBroadcast(
            ctx, 1,
            Intent(ctx, CallActionReceiver::class.java).apply {
                action = ACTION_ACCEPT
                putExtra(EXTRA_REQUEST_ID, requestId)
                putExtra(EXTRA_CALLER_NAME, callerName)
                putExtra(EXTRA_USER_CODE, userCode)
                putExtra(EXTRA_CHANNEL, channel)
                putExtra(EXTRA_KIND, kind)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Decline action
        val declineIntent = PendingIntent.getBroadcast(
            ctx, 2,
            Intent(ctx, CallActionReceiver::class.java).apply {
                action = ACTION_DECLINE
                putExtra(EXTRA_REQUEST_ID, requestId)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val caller = Person.Builder()
            .setName(callerName)
            .setImportant(true)
            .setIcon(IconCompat.createWithResource(ctx, R.mipmap.ic_launcher))
            .build()

        val notifBuilder = NotificationCompat.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("📞 Incoming Audio Call")
            .setContentText("$callerName  $userCode")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setFullScreenIntent(fullScreenIntent, true)
            .setOngoing(true)
            .setAutoCancel(false)
            .setTimeoutAfter(60_000) // Auto-cancel after 60s (missed call)
            .setColor(Color.parseColor("#8B0D1A"))
            .setLights(Color.parseColor("#8B0D1A"), 500, 500)
            .setVibrate(longArrayOf(0, 500, 300, 500))
            .setSound(null) // We play ringtone manually for more control

        // CallStyle notification on Android 12+ (API 31+) — proper WhatsApp look
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            notifBuilder.setStyle(
                NotificationCompat.CallStyle.forIncomingCall(caller, declineIntent, acceptIntent)
                    .setIsVideo(kind == "video")
            )
        } else {
            // Fallback for older Android: add action buttons manually
            notifBuilder
                .addAction(
                    NotificationCompat.Action.Builder(
                        R.mipmap.ic_launcher, "✅ Accept", acceptIntent
                    ).build()
                )
                .addAction(
                    NotificationCompat.Action.Builder(
                        R.mipmap.ic_launcher, "❌ Decline", declineIntent
                    ).build()
                )
        }

        val notification = notifBuilder.build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    // ── Ringtone ──────────────────────────────────────────────────────────────

    private fun startRingtone() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            // Respect device ringer mode
            if (am.ringerMode == AudioManager.RINGER_MODE_SILENT) return

            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            ringtone = RingtoneManager.getRingtone(applicationContext, uri)?.also {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    it.isLooping = true
                }
                it.audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                it.play()
            }
        } catch (_: Exception) {}
    }

    // ── Vibration ─────────────────────────────────────────────────────────────

    private fun startVibration() {
        val pattern = longArrayOf(0, 1000, 500, 1000, 500, 1000)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vibratorManager?.defaultVibrator?.vibrate(
                    VibrationEffect.createWaveform(pattern, 0)
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(pattern, 0)
                }
            }
        } catch (_: Exception) {}
    }

    private fun stopRingtoneAndVibration() {
        try { ringtone?.stop() } catch (_: Exception) {}
        try { vibrator?.cancel() } catch (_: Exception) {}
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                vibratorManager?.defaultVibrator?.cancel()
            }
        } catch (_: Exception) {}
        ringtone = null; vibrator = null; vibratorManager = null
    }

    override fun onDestroy() {
        stopRingtoneAndVibration()
        super.onDestroy()
    }

    // ── Notification channel ──────────────────────────────────────────────────

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (mgr.getNotificationChannel(CHANNEL_ID) == null) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "Incoming Calls",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Incoming audio call notifications"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    enableLights(true)
                    lightColor = Color.parseColor("#8B0D1A")
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 500, 300, 500)
                    setSound(null, null) // Ringtone managed by service
                }
                mgr.createNotificationChannel(ch)
            }
        }
    }
}
