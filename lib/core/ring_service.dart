import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'native_audio.dart';

/// Plays a soft ringback tone (assets/ringback.wav) in the earpiece and auto-stops
/// after 60 seconds. Used for the outgoing call ring and the chat-request ring.
///
/// The ring is routed to the EARPIECE (like a real phone ring), never the
/// loudspeaker: the native side puts Android in communication mode with the
/// earpiece selected, and the player itself uses the voice-communication usage.
class RingService {
  RingService._();
  static final RingService instance = RingService._();

  final AudioPlayer _player = AudioPlayer();
  Timer? _stopTimer;
  bool _playing = false;

  static const int ringSeconds = 60;

  /// Android audio context that plays through the earpiece.
  static final AudioContext _earpieceCtx = AudioContext(
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.voiceCommunication,
      contentType: AndroidContentType.speech,
      audioMode: AndroidAudioMode.inCommunication,
      isSpeakerphoneOn: false,
    ),
  );

  /// Start ringing. Auto-stops after [ringSeconds].
  /// [onTimeout] is called when the 60s limit is reached.
  Future<void> start({void Function()? onTimeout}) async {
    if (_playing) return;
    _playing = true;
    try {
      // Earpiece routing first, then start the tone.
      await NativeAudio.startRingAudio();
      await _player.setReleaseMode(ReleaseMode.loop);
      // Soft phone-style ringback tone (not the loud ring.mp3), earpiece only
      await _player.setVolume(0.8);
      await _player.play(AssetSource('ringback.wav'), ctx: _earpieceCtx);
    } catch (_) {}

    _stopTimer?.cancel();
    _stopTimer = Timer(const Duration(seconds: ringSeconds), () {
      stop();
      onTimeout?.call();
    });
  }

  /// Stop ringing immediately.
  Future<void> stop() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    if (!_playing) return;
    _playing = false;
    try {
      await _player.stop();
    } catch (_) {}
    await NativeAudio.stopRingAudio();
  }

  bool get isPlaying => _playing;
}
