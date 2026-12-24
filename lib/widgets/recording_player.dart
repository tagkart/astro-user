import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../core/app_colors.dart';

/// Stream-only call-recording player (signed, expiring link; no download).
///
///  - play / pause
///  - seek bar: drag to any point of the recording
///  - -10 s / +10 s buttons to go back or forward
///  - only one recording plays at a time
///
/// Used under the call line in Chat and on the call cards of the History screen.
class RecordingPlayer extends StatefulWidget {
  final String url;

  /// Length known to the server (0 = unknown; it is read from the file).
  final int durationSec;
  final int expiresInDays;

  /// When the call was recorded, e.g. "24 Dec, 02:41 AM – 02:42 AM".
  final String timeLabel;
  final EdgeInsetsGeometry margin;

  const RecordingPlayer({
    super.key,
    required this.url,
    this.durationSec = 0,
    this.expiresInDays = 0,
    this.timeLabel = '',
    this.margin = EdgeInsets.zero,
  });

  @override
  State<RecordingPlayer> createState() => _RecordingPlayerState();
}

class _RecordingPlayerState extends State<RecordingPlayer> {
  /// The player that is playing now (a new one pauses the previous).
  static _RecordingPlayerState? _active;

  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription> _subs = [];
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration _total = Duration.zero;
  bool _loading = false;
  bool _sourceSet = false;
  bool _dragging = false;
  double _dragMs = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _total = Duration(seconds: widget.durationSec);
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _state = s);
    }));
    _subs.add(_player.onPositionChanged.listen((p) {
      if (mounted && !_dragging) setState(() => _pos = p);
    }));
    _subs.add(_player.onDurationChanged.listen((d) {
      if (mounted && d.inMilliseconds > 0) setState(() => _total = d);
    }));
    _subs.add(_player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _pos = Duration.zero);
    }));
    _preload();
  }

  /// Read the real length (and get ready to seek) before the first play.
  Future<void> _preload() async {
    try {
      await _player.setSourceUrl(widget.url);
      _sourceSet = true;
      final d = await _player.getDuration();
      if (mounted && d != null && d.inMilliseconds > 0) {
        setState(() => _total = d);
      }
    } catch (_) {
      // Played on tap instead; an error is shown then if it really fails.
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    if (identical(_active, this)) _active = null;
    _player.dispose();
    super.dispose();
  }

  Future<void> _pauseQuiet() async {
    try {
      await _player.pause();
    } catch (_) {}
  }

  Future<void> _toggle() async {
    if (_state == PlayerState.playing) {
      await _player.pause();
      return;
    }
    // One recording at a time
    final other = _active;
    if (other != null && !identical(other, this)) other._pauseQuiet();
    _active = this;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_state == PlayerState.completed || !_sourceSet) {
        await _player.play(UrlSource(widget.url));
        _sourceSet = true;
      } else {
        await _player.resume(); // paused, or stopped with the file loaded
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not play. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _seekTo(Duration d) async {
    var target = d < Duration.zero ? Duration.zero : d;
    if (_total.inMilliseconds > 0 && target > _total) target = _total;
    try {
      await _player.seek(target);
    } catch (_) {}
    if (mounted) setState(() => _pos = target);
  }

  Future<void> _skip(int seconds) => _seekTo(_pos + Duration(seconds: seconds));

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final playing = _state == PlayerState.playing;
    final totalMs = _total.inMilliseconds.toDouble();
    final canSeek = totalMs > 0;
    final curMs = (_dragging ? _dragMs : _pos.inMilliseconds.toDouble())
        .clamp(0.0, canSeek ? totalMs : 1.0);
    final shownPos = _dragging ? Duration(milliseconds: _dragMs.round()) : _pos;
    final exp = widget.expiresInDays;
    final caption = _error ??
        [
          if (widget.timeLabel.isNotEmpty) widget.timeLabel,
          if (exp > 0) '$exp day${exp == 1 ? '' : 's'} left',
        ].join(' · ');

    return Container(
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: GestureDetector(
              onTap: _loading ? null : _toggle,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 24),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.mic_rounded,
                        size: 13, color: AppColors.primary),
                    const SizedBox(width: 4),
                    const Text('Call Recording',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        )),
                    const Spacer(),
                    Text(
                      canSeek
                          ? '${_fmt(shownPos)} / ${_fmt(_total)}'
                          : _fmt(shownPos),
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: AppColors.primary,
                    inactiveTrackColor: AppColors.primary.withOpacity(0.18),
                    thumbColor: AppColors.primary,
                    disabledThumbColor: AppColors.primary.withOpacity(0.35),
                    disabledActiveTrackColor:
                        AppColors.primary.withOpacity(0.35),
                    disabledInactiveTrackColor:
                        AppColors.primary.withOpacity(0.12),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 14),
                  ),
                  child: SizedBox(
                    height: 26,
                    child: Slider(
                      min: 0,
                      max: canSeek ? totalMs : 1,
                      value: curMs,
                      onChangeStart: canSeek
                          ? (v) => setState(() {
                                _dragging = true;
                                _dragMs = v;
                              })
                          : null,
                      onChanged:
                          canSeek ? (v) => setState(() => _dragMs = v) : null,
                      onChangeEnd: canSeek
                          ? (v) async {
                              setState(() => _dragging = false);
                              await _seekTo(Duration(milliseconds: v.round()));
                            }
                          : null,
                    ),
                  ),
                ),
                Row(
                  children: [
                    _SkipButton(
                      icon: Icons.replay_10_rounded,
                      tooltip: 'Back 10 seconds',
                      onTap: canSeek ? () => _skip(-10) : null,
                    ),
                    Expanded(
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10.5,
                          color: _error != null
                              ? AppColors.danger
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    _SkipButton(
                      icon: Icons.forward_10_rounded,
                      tooltip: 'Forward 10 seconds',
                      onTap: canSeek ? () => _skip(10) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const _SkipButton(
      {required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon,
                size: 24,
                color: onTap == null
                    ? AppColors.primary.withOpacity(0.3)
                    : AppColors.primary),
          ),
        ),
      );
}
