package com.astrobhushan.user

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Handles Accept / Decline button taps from the notification shade.
 * Also handles missed-call auto-dismiss.
 *
 * On Accept: stops service + launches CallInvitationActivity (which opens Flutter).
 * On Decline: stops service + sends broadcast Flutter listens to via MethodChannel.
 */
class CallActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val requestId  = intent.getStringExtra(CallForegroundService.EXTRA_REQUEST_ID)  ?: ""
        val callerName = intent.getStringExtra(CallForegroundService.EXTRA_CALLER_NAME) ?: ""
        val userCode   = intent.getStringExtra(CallForegroundService.EXTRA_USER_CODE)   ?: ""
        val channel    = intent.getStringExtra(CallForegroundService.EXTRA_CHANNEL)     ?: ""
        val kind       = intent.getStringExtra(CallForegroundService.EXTRA_KIND)        ?: "audio"

        // Always stop ringtone + foreground service first
        val stopService = Intent(context, CallForegroundService::class.java).apply {
            action = CallForegroundService.ACTION_STOP
        }
        context.startService(stopService)

        // Cancel notification
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(CallForegroundService.NOTIFICATION_ID)

        when (intent.action) {
            CallForegroundService.ACTION_ACCEPT -> {
                // Launch CallInvitationActivity → Flutter incoming call screen opens
                val activityIntent = CallInvitationActivity.createIntent(
                    context, callerName, userCode, requestId, channel, kind
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(activityIntent)

                // Also send broadcast to Flutter via MethodChannel in MainActivity
                sendToFlutter(context, "accept", requestId, callerName, userCode, channel, kind)
            }

            CallForegroundService.ACTION_DECLINE -> {
                // Send broadcast to Flutter to trigger decline API call
                sendToFlutter(context, "decline", requestId, callerName, userCode, channel, kind)
            }
        }
    }

    private fun sendToFlutter(
        context:    Context,
        action:     String,
        requestId:  String,
        callerName: String,
        userCode:   String,
        channel:    String,
        kind:       String
    ) {
        // Store in shared prefs so Flutter can read it on next resume
        val prefs = context.getSharedPreferences("call_prefs", Context.MODE_PRIVATE)
        prefs.edit()
            .putString("pending_call_action", action)
            .putString("pending_request_id",  requestId)
            .putString("pending_caller_name", callerName)
            .putString("pending_user_code",   userCode)
            .putString("pending_channel",     channel)
            .putString("pending_kind",        kind)
            .apply()

        // Also send a local broadcast — MainActivity listens when app is foreground
        val localBroadcast = Intent("com.astrobhushan.user.CALL_ACTION").apply {
            putExtra("action",     action)
            putExtra("request_id", requestId)
            putExtra("caller_name", callerName)
            putExtra("user_code",  userCode)
            putExtra("channel",    channel)
            putExtra("kind",       kind)
        }
        context.sendBroadcast(localBroadcast)
    }
}
