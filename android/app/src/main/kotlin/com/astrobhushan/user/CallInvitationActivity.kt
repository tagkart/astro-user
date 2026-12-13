package com.astrobhushan.user

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Dedicated full-screen Activity for incoming calls.
 * Launched by CallForegroundService via fullScreenIntent.
 * Works over the lock screen and wakes the device screen.
 */
class CallInvitationActivity : FlutterActivity() {

    companion object {
        const val EXTRA_CALLER_NAME = "caller_name"
        const val EXTRA_USER_CODE   = "user_code"
        const val EXTRA_REQUEST_ID  = "request_id"
        const val EXTRA_CHANNEL     = "channel"
        const val EXTRA_KIND        = "kind"

        fun createIntent(
            context: Context,
            callerName: String,
            userCode: String,
            requestId: String,
            channel: String,
            kind: String = "audio"
        ): Intent = Intent(context, CallInvitationActivity::class.java).apply {
            putExtra(EXTRA_CALLER_NAME, callerName)
            putExtra(EXTRA_USER_CODE,   userCode)
            putExtra(EXTRA_REQUEST_ID,  requestId)
            putExtra(EXTRA_CHANNEL,     channel)
            putExtra(EXTRA_KIND,        kind)
            // Required flags so it launches over other apps and lock screen
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            addFlags(Intent.FLAG_ACTIVITY_NO_USER_ACTION)
            // Extra so MainActivity / Flutter knows this was a call launch
            putExtra("show_incoming_call", true)
        }
    }

    /** Own Flutter engine: needs the call audio channel + keep-alive too. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        CallAudioChannel.register(this, flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        applyLockScreenFlags()
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        applyLockScreenFlags()
    }

    private fun applyLockScreenFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            km.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED        or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON          or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON          or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD        or
                WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON
            )
        }
        // Keep screen bright during the call invitation
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onDestroy() {
        super.onDestroy()
        // Stop the foreground service when this Activity is destroyed
        val stopIntent = Intent(this, CallForegroundService::class.java)
        stopIntent.action = CallForegroundService.ACTION_STOP
        try { startService(stopIntent) } catch (_: Exception) {}
        // The call (and its Flutter engine) ends with this Activity
        if (isFinishing) OngoingCallService.stop(this)
    }
}
