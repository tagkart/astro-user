package com.astrobhushan.user

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        const val RINGTONE_CHANNEL = "com.astrobhushan.user/ringtone"
        const val AUDIO_CHANNEL    = CallAudioChannel.NAME
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Call audio routing + keep-alive service (shared with CallInvitationActivity)
        CallAudioChannel.register(this, flutterEngine)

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

    override fun onDestroy() {
        // App closed during a call: never leave the service / locks behind
        if (isFinishing) OngoingCallService.stop(this)
        super.onDestroy()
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
