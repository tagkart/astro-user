import 'dart:async';
import 'package:audioplayers/audioplayers.dart';

/// Plays assets/ring.mp3 and auto-stops after 60 seconds (same as website).
class RingService {
  RingService._();
  static final RingService instance = RingService._();

  final AudioPlayer _player = AudioPlayer();
  Timer? _stopTimer;
  bool _playing = false;

  static const int ringSeconds = 60;

  /// Start ringing. Auto-stops after [ringSeconds].
  /// [onTimeout] is called when the 60s limit is reached.
  Future<void> start({void Function()? onTimeout}) async {
    if (_playing) return;
    _playing = true;
    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('ring.mp3'));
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
  }

  bool get isPlaying => _playing;
}
