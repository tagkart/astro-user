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

  static Future<void> setSpeaker(bool on) async {
    try { await _ch.invokeMethod('setSpeaker', {'on': on}); } catch (_) {}
  }

  /// Back to normal media mode.
  static Future<void> endCall() async {
    try { await _ch.invokeMethod('endCall'); } catch (_) {}
  }
}
