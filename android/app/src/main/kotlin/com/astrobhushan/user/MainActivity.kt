package com.astrobhushan.user

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        const val RINGTONE_CHANNEL = "com.astrobhushan.user/ringtone"
        const val AUDIO_CHANNEL    = "com.astrobhushan.user/audio"
    }

    /** Speaker on/off for the WebView call (earpiece when off). */
    private fun setSpeaker(am: AudioManager, on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (on) {
                val speaker = am.availableCommunicationDevices
                    .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                if (speaker != null) am.setCommunicationDevice(speaker)
            } else {
                am.clearCommunicationDevice() // back to earpiece / headset
            }
        } else {
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = on
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Audio routing for calls that run inside the WebView (web ZEGO engine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL)
            .setMethodCallHandler { call, result ->
                val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                try {
                    when (call.method) {
                        "startCall" -> {
                            am.mode = AudioManager.MODE_IN_COMMUNICATION
                            setSpeaker(am, false)
                            result.success(null)
                        }
                        "setSpeaker" -> {
                            setSpeaker(am, call.argument<Boolean>("on") == true)
                            result.success(null)
                        }
                        "endCall" -> {
                            setSpeaker(am, false)
                            am.mode = AudioManager.MODE_NORMAL
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("AUDIO", e.message, null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RINGTONE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRingtone" -> {
                        RingtoneHandler.startRingtone(this)
                        result.success(null)
                    }
                    "stopRingtone" -> {
                        RingtoneHandler.stopRingtone()
                        result.success(null)
                    }
                    "vibrate" -> {
                        RingtoneHandler.startVibration(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyCallScreenFlags()
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        applyCallScreenFlags()
    }

    private fun applyCallScreenFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON   or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON   or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
            )
        }
    }
}
