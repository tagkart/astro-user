package com.astrobhushan.user

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.webkit.WebView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

/**
 * "com.astrobhushan.user/audio" MethodChannel, shared by MainActivity and
 * CallInvitationActivity (each runs its own Flutter engine).
 *
 *  startCall        call audio mode + EARPIECE + OngoingCallService
 *  setSpeaker {on}  speaker / earpiece (only changes when the user taps)
 *  endCall          normal mode + stop OngoingCallService
 *  keepAlive {on}   only the keep-alive service
 *  keepWebViewAlive {id}  keep the hidden call WebView's renderer important
 *
 * The call audio runs inside a WebView (Chromium WebRTC). Chromium changes the
 * audio route by itself when the call audio starts (often to the loudspeaker),
 * which overwrote our earpiece / speaker choice. The wanted route is now kept
 * here and put back whenever something else changes it.
 */
object CallAudioChannel {
    const val NAME = "com.astrobhushan.user/audio"

    @Volatile private var inCall = false
    @Volatile private var wantSpeaker = false
    @Volatile private var ringActive = false

    private var fixes = 0 // route corrections this call (stops a tug-of-war)
    private var listener: Any? = null
    private val main = Handler(Looper.getMainLooper())

    fun register(context: Context, engine: FlutterEngine) {
        val app = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
            .setMethodCallHandler { call, result ->
                val am = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                try {
                    when (call.method) {
                        "ringAudio" -> {
                            // Outgoing-call ring must play in the EARPIECE, not
                            // the loudspeaker. Same routing as a live call, but
                            // without the foreground service / route watcher.
                            ringActive = true
                            am.mode = AudioManager.MODE_IN_COMMUNICATION
                            applyRoute(am) // wantSpeaker == false -> earpiece
                            result.success(null)
                        }
                        "stopRingAudio" -> {
                            ringActive = false
                            if (!inCall) {
                                clearRoute(am)
                                am.mode = AudioManager.MODE_NORMAL
                            }
                            result.success(null)
                        }
                        "startCall" -> {
                            ringActive = false
                            inCall = true
                            wantSpeaker = false // every call starts on the earpiece
                            fixes = 0
                            am.mode = AudioManager.MODE_IN_COMMUNICATION
                            applyRoute(am)
                            watchRoute(am)
                            OngoingCallService.start(context)
                            result.success(null)
                        }
                        "setSpeaker" -> {
                            wantSpeaker = call.argument<Boolean>("on") == true
                            fixes = 0
                            if (am.mode != AudioManager.MODE_IN_COMMUNICATION) {
                                am.mode = AudioManager.MODE_IN_COMMUNICATION
                            }
                            applyRoute(am)
                            result.success(null)
                        }
                        "endCall" -> {
                            inCall = false
                            ringActive = false
                            wantSpeaker = false
                            unwatchRoute(am)
                            clearRoute(am)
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

    /** Put the call audio on the wanted output (speaker, or earpiece / headset). */
    private fun applyRoute(am: AudioManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = am.availableCommunicationDevices
            val target = if (wantSpeaker) {
                devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
            } else {
                // A plugged / Bluetooth headset wins over the earpiece
                val order = intArrayOf(
                    AudioDeviceInfo.TYPE_WIRED_HEADSET,
                    AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                    AudioDeviceInfo.TYPE_USB_HEADSET,
                    AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                    AudioDeviceInfo.TYPE_BLE_HEADSET,
                    AudioDeviceInfo.TYPE_BUILTIN_EARPIECE,
                )
                var best: AudioDeviceInfo? = null
                for (t in order) {
                    best = devices.firstOrNull { it.type == t }
                    if (best != null) break
                }
                best
            }
            val ok = target != null && am.setCommunicationDevice(target)
            if (!ok) {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = wantSpeaker
            }
        } else {
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = wantSpeaker
        }
    }

    private fun clearRoute(am: AudioManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.clearCommunicationDevice()
        }
        @Suppress("DEPRECATION")
        am.isSpeakerphoneOn = false
    }

    /** Android 12+: when someone else changes the call output, put ours back. */
    private fun watchRoute(am: AudioManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || listener != null) return
        val l = AudioManager.OnCommunicationDeviceChangedListener { device ->
            if (!inCall || fixes >= 30) return@OnCommunicationDeviceChangedListener
            val onSpeaker = device?.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            if (onSpeaker != wantSpeaker) {
                fixes++
                main.postDelayed({ if (inCall) applyRoute(am) }, 150)
            }
        }
        am.addOnCommunicationDeviceChangedListener({ r -> main.post(r) }, l)
        listener = l
    }

    private fun unwatchRoute(am: AudioManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val l = listener as? AudioManager.OnCommunicationDeviceChangedListener ?: return
        try { am.removeOnCommunicationDeviceChangedListener(l) } catch (_: Exception) {}
        listener = null
    }
}