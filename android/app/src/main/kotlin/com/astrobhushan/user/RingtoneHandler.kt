package com.astrobhushan.user

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Handles ringtone + vibration for incoming calls.
 * Called from MainActivity via MethodChannel.
 */
object RingtoneHandler {

    private var ringtone: Ringtone? = null
    private var vibrator: Vibrator? = null
    private var vibratorManager: VibratorManager? = null

    fun startRingtone(context: Context) {
        stopRingtone() // Stop any existing instance first

        val am = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

        // Respect silent/vibrate mode
        if (am.ringerMode == AudioManager.RINGER_MODE_SILENT) {
            // Silent mode — just vibrate
            startVibration(context)
            return
        }

        // Play system ringtone
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            ringtone = RingtoneManager.getRingtone(context.applicationContext, uri)?.also {
                it.audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    it.isLooping = true
                }
                it.play()
            }
        } catch (_: Exception) {}

        // Vibrate regardless of ringtone (vibrate mode will silence ringtone but vibrate)
        if (am.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
            startVibration(context)
        } else {
            // Also vibrate in normal mode (like WhatsApp)
            startVibration(context)
        }
    }

    fun stopRingtone() {
        try { ringtone?.stop(); ringtone = null } catch (_: Exception) {}
        try { vibrator?.cancel(); vibrator = null } catch (_: Exception) {}
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                vibratorManager?.defaultVibrator?.cancel()
                vibratorManager = null
            }
        } catch (_: Exception) {}
    }

    fun startVibration(context: Context) {
        val pattern = longArrayOf(0, 800, 400, 800, 400, 800, 400)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                vibratorManager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vibratorManager?.defaultVibrator?.vibrate(
                    VibrationEffect.createWaveform(pattern, 0) // 0 = repeat
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(pattern, 0)
                }
            }
        } catch (_: Exception) {}
    }
}
