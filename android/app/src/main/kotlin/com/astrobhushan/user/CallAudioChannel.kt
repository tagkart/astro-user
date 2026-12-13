package com.astrobhushan.user

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.webkit.WebView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

/**
 * "com.astrobhushan.user/audio" MethodChannel, shared by MainActivity and
 * CallInvitationActivity (each runs its own Flutter engine).
 *
 *  startCall        call audio mode + earpiece + OngoingCallService
 *  setSpeaker {on}  speaker / earpiece
 *  endCall          normal mode + stop OngoingCallService
 *  keepAlive {on}   only the keep-alive service
 *  keepWebViewAlive {id}  keep the hidden call WebView's renderer important
 */
object CallAudioChannel {
    const val NAME = "com.astrobhushan.user/audio"

    fun register(context: Context, engine: FlutterEngine) {
        val app = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
            .setMethodCallHandler { call, result ->
                val am = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                try {
                    when (call.method) {
                        "startCall" -> {
                            am.mode = AudioManager.MODE_IN_COMMUNICATION
                            setSpeaker(am, false)
                            OngoingCallService.start(context)
                            result.success(null)
                        }
                        "setSpeaker" -> {
                            setSpeaker(am, call.argument<Boolean>("on") == true)
                            result.success(null)
                        }
                        "endCall" -> {
                            setSpeaker(am, false)
                            am.mode = AudioManager.MODE_NORMAL
                            OngoingCallService.stop(app)
                            result.success(null)
                        }
                        "keepAlive" -> {
                            if (call.argument<Boolean>("on") == true) OngoingCallService.start(context)
                            else OngoingCallService.stop(app)
                            result.success(null)
                        }
                        "keepWebViewAlive" -> {
                            val id = call.argument<Number>("id")?.toLong()
                            if (id != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                WebViewFlutterAndroidExternalApi.getWebView(engine, id)
                                    ?.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false)
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("AUDIO", e.message, null)
                }
            }
    }

    /** Speaker on/off for the call (earpiece / headset when off). */
    private fun setSpeaker(am: AudioManager, on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (on) {
                val speaker = am.availableCommunicationDevices
                    .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                if (speaker != null) am.setCommunicationDevice(speaker)
            } else {
                am.clearCommunicationDevice()
            }
        } else {
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = on
        }
    }
}
