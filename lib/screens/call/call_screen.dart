import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../core/constants.dart';
import '../../core/ring_service.dart';
import '../../models/chat_session.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// Call Screen — full active call UI (web call via ZEGO inside a hidden WebView,
// same engine as the website / admin panel).
// Receives extras: {'urgent': bool, 'session': ChatSession, 'roomId':..., 'token':..., 'appId':...}
// ═══════════════════════════════════════════════════════════════════════════════
class CallScreen extends ConsumerStatefulWidget {
  final bool urgent;
  final ChatSession session;
  final String? roomId;
  final String? token;
  final int? appId;

  const CallScreen({
    super.key,
    required this.urgent,
    required this.session,
    this.roomId,
    this.token,
    this.appId,
  });

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with TickerProviderStateMixin {
  // ── Call state ───────────────────────────────────────────────────────────
  CallPhase _phase = CallPhase.connecting;
  int _elapsedSeconds = 0;
  double _charged = 0.0;
  bool _isSpeaker = false;
  bool _isMuted = false;
  bool _failed = false;
  String _failedMsg = '';
  Timer? _timer;

  // ── ZEGO web call (hidden WebView) ────────────────────────────────────────
  WebViewController? _controller;

  // ── Pulse animation ──────────────────────────────────────────────────────
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  static const int _freeSeconds = 60;

  double get _ratePerMin => widget.urgent
      ? widget.session.urgentCallRatePerMinute
      : widget.session.callRatePerMinute;

  double get _ratePerSec => _ratePerMin / 60;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));

    // Pulse animation
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.95, end: 1.08).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );

    // Start ring.mp3 — auto-stops at 60s (same as website)
    RingService.instance.start(onTimeout: () {
      // 60s elapsed, no one picked up → auto disconnect
      if (mounted && _phase == CallPhase.connecting) {
        Navigator.of(context).pop();
      }
    });

    // Hidden WebView that runs the ZEGO web call engine (same as website/admin).
    // The page posts events back over the 'AstroCall' JS channel.
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'AstroCall',
        onMessageReceived: (JavaScriptMessage message) {
          _handleRtcMessage(message.message);
        },
      )
      ..loadRequest(Uri.parse(AppConstants.webCallPageUrl));

    _startWebRtc();
  }

  // ── Start the ZEGO room inside the WebView ───────────────────────────────
  void _startWebRtc() {
    final user = ref.read(authProvider).user;
    final roomId = widget.roomId ?? '';
    final token = widget.token ?? '';
    final appId = widget.appId ?? AppConstants.zegoAppId;
    final userId = user?.id.toString() ?? '0';
    final userName = user?.name ?? 'User';

    final js = """
(function(){
  if (window.appCall && typeof window.appCall.start === 'function') {
    window.appCall.start({
      appId: $appId,
      server: ${AppConstants.zegoServerSecret},
      roomId: ${jsonEncode(roomId)},
      token: ${jsonEncode(token)},
      streamId: ${jsonEncode(roomId)},
      userId: ${jsonEncode(userId)},
      userName: ${jsonEncode(userName)}
    });
  } else {
    AstroCall.postMessage(JSON.stringify({type: 'error', data: {message: 'Call engine not ready'}}));
  }
})();
""";
    final controller = _controller;
    if (controller != null) {
      controller.runJavaScript(js);
    }
  }

  // ── Handle events pushed from the WebView page ───────────────────────────
  void _handleRtcMessage(String raw) {
    if (!mounted) return;
    Map<String, dynamic> msg = <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) msg = decoded;
    } catch (_) {
      return;
    }
    final type = (msg['type'] as String? ?? '').toLowerCase();
    if (type == 'connected') {
      RingService.instance.stop();
      if (_phase == CallPhase.connecting && !_failed) {
        setState(() => _phase = CallPhase.active);
        _startTimer();
      }
    } else if (type == 'ended' || type == 'remoteLeft') {
      RingService.instance.stop();
      _endCall(confirm: false);
    } else if (type == 'error') {
      RingService.instance.stop();
      final data = msg['data'];
      final msgText =
          data is Map ? (data['message'] as String? ?? 'Call failed') : 'Call failed';
      if (mounted) {
        setState(() {
          _failed = true;
          _failedMsg = msgText;
        });
      }
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _elapsedSeconds++;
        final billable = _elapsedSeconds - _freeSeconds;
        if (billable > 0) {
          _charged = billable * _ratePerSec;
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseCtrl.dispose();
    RingService.instance.stop(); // ensure ring stops on any exit
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
    super.dispose();
  }

  String get _timeLabel {
    final m = _elapsedSeconds ~/ 60;
    final s = _elapsedSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _endCall({bool confirm = true}) async {
    if (!mounted) return;
    if (confirm) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('End Call?'),
          content: Text(
            'Duration: $_timeLabel\nCharged: ₹${_charged.toStringAsFixed(2)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continue'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('End Call'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    try {
      final controller = _controller;
      if (controller != null) {
        controller.runJavaScript('window.appCall.end();');
      }
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final astrologer = ref.watch(homeProvider).astrologer;

    return PopScope(
      canPop: _phase != CallPhase.active,
      onPopInvoked: (didPop) {
        if (!didPop && _phase == CallPhase.active) _endCall();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF1A1A2E),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: _controller != null
                    ? WebViewWidget(controller: _controller!)
                    : const SizedBox.shrink(),
              ),
              _failed
                  ? _buildFailed()
                  : _phase == CallPhase.connecting
                      ? _buildConnecting(astrologer)
                      : _buildActive(astrologer),
            ],
          ),
        ),
      ),
    );
  }

  // ── Failed (error) state ───────────────────────────────────────────────────
  Widget _buildFailed() {
    return Column(
      mainAxisAlignmentAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(),
        const Text('📵', style: TextStyle(fontSize: 48)),
        const SizedBox(height: 16),
        const Text(
          'Call failed',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            _failedMsg,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 14,
              color: Colors.white70,
            ),
          ),
        ),
        const SizedBox(height: 24),
        GestureDetector(
          onTap: () => _endCall(confirm: false),
          child: Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.danger,
            ),
            child: const Icon(Icons.call_end_rounded,
                color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 48),
      ],
    );
  }

  // ── Connecting ────────────────────────────────────────────────────────────
  Widget _buildConnecting(dynamic astrologer) {
    return Column(
      mainAxisAlignmentAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(),

        // Initial avatar (letter instead of photo/emoji)
        ScaleTransition(
          scale: _pulseAnim,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withOpacity(0.2),
              border: Border.all(
                  color: AppColors.primary.withOpacity(0.5), width: 2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.3),
                  blurRadius: 24,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: ClipOval(
              child: _InitialAvatar(
                name: astrologer.name,
                size: 120,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),

        Text(
          astrologer.name.isNotEmpty ? astrologer.name : 'Astro Bhushan',
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),

        // Ringing indicator
        Row(
          mainAxisAlignmentAlignment: MainAxisAlignment.center,
          children: [
            const Text('🔔', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            const Text(
              'Ringing...',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 14,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Rate badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            widget.urgent
                ? '⚡ Urgent · ₹${_ratePerMin.toStringAsFixed(0)}/min'
                : '₹${_ratePerMin.toStringAsFixed(0)}/min · First 60 sec free',
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12,
              color: Colors.white,
            ),
          ),
        ),

        const Spacer(),

        // End call
        GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.danger,
            ),
            child: const Icon(Icons.call_end_rounded,
                color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 48),
      ],
    );
  }

  // ── Active call ───────────────────────────────────────────────────────────
  Widget _buildActive(dynamic astrologer) {
    final isFree = _elapsedSeconds < _freeSeconds;

    return Column(
      children: [
        const Spacer(),

        // Initial avatar (letter instead of photo/emoji)
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                color: AppColors.primary.withOpacity(0.5), width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.3),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: ClipOval(
            child: _InitialAvatar(
              name: astrologer.name,
              size: 100,
            ),
          ),
        ),
        const SizedBox(height: 16),

        Text(
          astrologer.name.isNotEmpty ? astrologer.name : 'Astro Bhushan',
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),

        // Timer
        Text(
          _timeLabel,
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 42,
            fontWeight: FontWeight.w300,
            color: Colors.white,
            letterSpacing: 4,
          ),
        ),
        const SizedBox(height: 10),

        // Rate + deducted
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Text(
                '₹${_ratePerMin.toStringAsFixed(0)}/min · Charged ₹${_charged.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 12,
                  color: Colors.white,
                ),
              ),
              if (isFree) ...[
                const SizedBox(height: 2),
                Text(
                  '🟢 Free · ${(_freeSeconds - _elapsedSeconds)}s remaining',
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 11,
                    color: Color(0xFF4ade80),
                  ),
                ),
              ],
            ],
          ),
        ),

        const Spacer(),

        // Action buttons
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Row(
            mainAxisAlignmentAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Mute
              _CallButton(
                icon: _isMuted
                    ? Icons.mic_off_rounded
                    : Icons.mic_rounded,
                label: _isMuted ? 'Unmute' : 'Mute',
                onTap: () => setState(() => _isMuted = !_isMuted),
                active: _isMuted,
                activeColor: AppColors.warning,
              ),

              // End call
              GestureDetector(
                onTap: () => _endCall(),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.danger,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.danger,
                        blurRadius: 20,
                        spreadRadius: -4,
                      ),
                    ],
                  ),
                  child: const Icon(Icons.call_end_rounded,
                      color: Colors.white, size: 32),
                ),
              ),

              // Speaker / Earpiece
              _CallButton(
                icon: _isSpeaker
                    ? Icons.volume_up_rounded
                    : Icons.hearing_rounded,
                label: _isSpeaker ? 'Speaker' : 'Earpiece',
                onTap: () => setState(() => _isSpeaker = !_isSpeaker),
                active: _isSpeaker,
                activeColor: AppColors.success,
              ),
            ],
          ),
        ),

        const SizedBox(height: 48),
      ],
    );
  }
}

// ── Call phase ────────────────────────────────────────────────────────────────
enum CallPhase { connecting, active }

// ── Initial avatar (letter instead of photo/emoji) ────────────────────────────
class _InitialAvatar extends StatelessWidget {
  final String name;
  final double size;

  const _InitialAvatar({required this.name, required this.size});

  String get _initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'A';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withOpacity(0.2),
      ),
      child: Text(
        _initial,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ── Call action button ────────────────────────────────────────────────────────
class _CallButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color activeColor;

  const _CallButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active
                  ? activeColor.withOpacity(0.2)
                  : Colors.white.withOpacity(0.12),
              border: Border.all(
                color: active
                    ? activeColor.withOpacity(0.6)
                    : Colors.white.withOpacity(0.2),
              ),
            ),
            child: Icon(icon,
                color: active ? activeColor : Colors.white, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 11,
              color: active ? activeColor : Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}
