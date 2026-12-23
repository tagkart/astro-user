import 'package:flutter/services.dart';

/// Phone audio routing for the WebView call (MainActivity "audio" channel).
/// MODE_IN_COMMUNICATION must be set BEFORE the call page opens the mic,
/// otherwise getUserMedia can fail with NotAllowedError on some phones.
class NativeAudio {
  NativeAudio._();
  static const _ch = MethodChannel('com.astrobhushan.user/audio');

  /// Call mode + earpiece.
  static Future<void> startCall() async {
    try { await _ch.invokeMethod('startCall'); } catch (_) {}
  }

  /// Outgoing-call ring: same earpiece routing as a call, no foreground service.
  static Future<void> startRingAudio() async {
    try { await _ch.invokeMethod('ringAudio'); } catch (_) {}
  }

  /// Ring finished (answered / declined / timed out): restore normal audio
  /// unless a live call has already taken over the route.
  static Future<void> stopRingAudio() async {
    try { await _ch.invokeMethod('stopRingAudio'); } catch (_) {}
  }

  static Future<void> setSpeaker(bool on) async {
    try { await _ch.invokeMethod('setSpeaker', {'on': on}); } catch (_) {}
  }

  /// Back to normal media mode. Also stops the keep-alive service.
  static Future<void> endCall() async {
    try { await _ch.invokeMethod('endCall'); } catch (_) {}
  }

  /// Keep the hidden call WebView's renderer at "important" priority even
  /// while it is not visible (screen off), so Android does not kill it.
  static Future<void> keepWebViewAlive(int webViewId) async {
    try { await _ch.invokeMethod('keepWebViewAlive', {'id': webViewId}); } catch (_) {}
  }
}
