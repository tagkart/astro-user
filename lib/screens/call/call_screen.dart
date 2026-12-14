import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../api/chat_api.dart';
import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/native_audio.dart';
import '../../core/ring_service.dart';
import '../../models/chat_session.dart';
import '../../providers/home_provider.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// Call Screen — same flow as the website user call:
//
//  1. Ringing : request_call.php rings the astrologer (admin app / panel),
//               ring.mp3 plays, auto-cancel after 60 s.
//  2. Poll    : call_status.php every 2 s → accepted / declined / ended.
//  3. Active  : join the ZEGO room inside a hidden WebView (app_call.html,
//               the same ZEGO web engine as the website / admin app).
//               The poll is the billing heartbeat; the server returns the
//               live seconds, free seconds and amount charged.
//  4. End     : end_call.php charges the last seconds (or stops the admin's
//               ring if it was never answered).
// ═══════════════════════════════════════════════════════════════════════════════

enum CallPhase { ringing, active, ended }

/// True when the last call really connected (answered). The chat screen reads
/// it after the call screen closes, to ask for feedback.
bool lastCallWasConnected = false;

class CallScreen extends ConsumerStatefulWidget {
  final bool urgent;
  final ChatSession session;

  const CallScreen({
    super.key,
    required this.urgent,
    required this.session,
  });

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with TickerProviderStateMixin {
  CallPhase _phase = CallPhase.ringing;
  String _endMessage = '';
  bool _endIsError = false;

  CallRequest? _req;
  Timer? _pollTimer;
  Timer? _tickTimer;
  bool _polling = false;

  // Live billing (server is the source of truth, refreshed every poll)
  int _elapsed = 0;
  double _charged = 0;
  int _freeSeconds = 60;
  late double _rate;

  bool _muted = false;
  bool _speaker = false;

  // Hidden WebView running the ZEGO web engine
  WebViewController? _web;
  bool _engineStarted = false;
  CallStatus? _joinInfo;

  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
    _rate = widget.urgent
        ? widget.session.urgentCallRatePerMinute
        : widget.session.callRatePerMinute;

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.95, end: 1.08).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );

    _startCall();
  }

  // ── 1. Ring the astrologer ────────────────────────────────────────────────
  Future<void> _startCall() async {
    lastCallWasConnected = false;
    // The mic must be allowed before ZEGO opens it (else NotAllowedError)
    final mic = await Permission.microphone.request();
    if (!mounted) return;
    if (!mic.isGranted) {
      _finish('Microphone permission is needed for calls. '
          'Please allow it in Settings → Apps → Astro Bhushan → Permissions.',
          isError: true);
      return;
    }

    RingService.instance.start(onTimeout: () {
      if (mounted && _phase == CallPhase.ringing) {
        _finish('No answer. Please try again in a little while.');
      }
    });

    try {
      final req = await ChatApi.instance.requestCall(urgent: widget.urgent);
      // The user left / cancelled while the request was in flight:
      // close it so the admin phone stops ringing.
      if (!mounted || _phase == CallPhase.ended) {
        if (req.requestId > 0) {
          ChatApi.instance.endCall(req.requestId).catchError((_) {});
        }
        return;
      }
      if (req.requestId <= 0) {
        _finish('Could not start the call. Please try again.', isError: true);
        return;
      }
      _req = req;
      _pollTimer =
          Timer.periodic(const Duration(seconds: 2), (_) => _pollStatus());
    } catch (e) {
      // Server message: offline, low balance, call switched off...
      _finish(e.toString(), isError: true);
    }
  }

  // ── 2. Poll the call ──────────────────────────────────────────────────────
  Future<void> _pollStatus() async {
    final req = _req;
    if (req == null || _polling || _phase == CallPhase.ended) return;
    _polling = true;
    CallStatus? fetched;
    try {
      fetched = await ChatApi.instance.callStatus(req.requestId);
    } catch (_) {
      fetched = null; // network blip: try again next tick
    }
    _polling = false;
    final st = fetched;
    if (st == null || !mounted || _phase == CallPhase.ended) return;

    if (st.isAccepted) {
      if (_phase == CallPhase.ringing) {
        RingService.instance.stop();
        setState(() => _phase = CallPhase.active);
        lastCallWasConnected = true;
        _joinRoom(st);
        // Smooth 1 s timer between polls; each poll corrects it
        _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && _phase == CallPhase.active) {
            setState(() => _elapsed++);
          }
        });
      }
      setState(() {
        _elapsed = st.elapsedSeconds;
        _charged = st.totalCharged;
        _freeSeconds = st.freeSeconds;
        if (st.ratePerMinute > 0) _rate = st.ratePerMinute;
      });
      return;
    }

    if (st.isRinging) return;

    // Call is over
    if (_phase == CallPhase.ringing) {
      _finish(st.status == 'declined'
          ? 'Astrologer is unavailable right now. Please try again later.'
          : 'Call was not answered.');
    } else {
      _charged = st.totalCharged > 0 ? st.totalCharged : _charged;
      _finish(st.reason == 'low_balance'
          ? 'Call ended — wallet balance is over. Please recharge.'
          : 'Call ended.');
    }
  }

  // ── 3. Join the ZEGO room (hidden WebView) ────────────────────────────────
  Future<void> _joinRoom(CallStatus st) async {
    _joinInfo = st;
    // Communication mode BEFORE the page asks for the mic
    await NativeAudio.startCall();
    if (!mounted || _phase == CallPhase.ended) return;

    final c = WebViewController(
      // Grant the page's getUserMedia({audio:true}) request
      onPermissionRequest: (request) => request.grant(),
    );
    c.setJavaScriptMode(JavaScriptMode.unrestricted);
    c.setBackgroundColor(Colors.transparent);
    c.addJavaScriptChannel('AstroCall',
        onMessageReceived: (m) => _onPageMessage(m.message));
    c.setNavigationDelegate(NavigationDelegate(
      onWebResourceError: (e) {
        if (e.isForMainFrame ?? true) {
          _finish('Call audio could not load (${e.description}).',
              isError: true);
        }
      },
    ));
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    c.loadRequest(Uri.parse(
        '${AppConstants.webCallPageUrl}?u=1&r=${_req?.requestId ?? 0}'));
    // Screen off: keep this WebView's renderer alive (not only while visible)
    if (platform is AndroidWebViewController) {
      NativeAudio.keepWebViewAlive(platform.webViewIdentifier);
    }
    setState(() => _web = c);
  }

  void _onPageMessage(String raw) {
    Map<String, dynamic> msg;
    try {
      final d = jsonDecode(raw);
      if (d is! Map<String, dynamic>) return;
      msg = d;
    } catch (_) {
      return;
    }
    switch (msg['type']) {
      case 'ready':
        _startEngine();
      case 'connected':
        // The WebView's WebRTC may switch the output when audio starts:
        // put back the user's choice (earpiece unless they tapped Speaker)
        for (final ms in const [300, 1500, 4000]) {
          Future.delayed(Duration(milliseconds: ms), () {
            if (mounted && _phase == CallPhase.active) NativeAudio.setSpeaker(_speaker);
          });
        }
      case 'remoteLeft':
        _finish('Call ended by the astrologer.');
      case 'error':
        _finish('Audio connect failed: ${msg['message'] ?? 'unknown error'}',
            isError: true);
      case 'log':
        debugPrint('[CallPage] ${msg['message']}');
    }
  }

  void _startEngine() {
    final c = _web;
    final req = _req;
    if (_engineStarted || c == null || req == null) return;
    _engineStarted = true;
    final st = _joinInfo;
    final roomId = (st?.roomId.isNotEmpty ?? false) ? st!.roomId : req.roomId;
    final userId = (st?.userId.isNotEmpty ?? false) ? st!.userId : req.userId;
    final token = (st?.token.isNotEmpty ?? false) ? st!.token : req.token;
    final appId = (st?.appId ?? 0) > 0
        ? st!.appId
        : (req.appId > 0 ? req.appId : AppConstants.zegoAppId);
    final cfg = {
      'appId': appId,
      'roomId': roomId,
      'token': token,
      'userId': userId,
      // Same stream name pattern as the website user
      'streamId': '${roomId}_${userId}_audio',
    };
    c.runJavaScript('window.appCall.start(${jsonEncode(cfg)})');
  }

  // ── Controls ──────────────────────────────────────────────────────────────
  void _toggleMute() {
    setState(() => _muted = !_muted);
    _web?.runJavaScript('window.appCall && window.appCall.setMute($_muted)');
  }

  void _toggleSpeaker() {
    setState(() => _speaker = !_speaker);
    NativeAudio.setSpeaker(_speaker);
  }

  Future<void> _hangUp() async {
    if (_phase == CallPhase.active) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('End Call?'),
          content: Text(
              'Duration: ${_fmt(_elapsed)}\nCharged: ₹${_liveCharge.toStringAsFixed(2)}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Continue'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('End Call'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    _finish(_phase == CallPhase.active ? 'Call ended.' : 'Call cancelled.');
  }

  // ── 4. End ────────────────────────────────────────────────────────────────
  void _finish(String message, {bool isError = false}) {
    if (_phase == CallPhase.ended) return;
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    RingService.instance.stop();
    final req = _req;
    if (req != null) {
      // Charges the last seconds / stops the admin's ring. Safe if the
      // server already ended it.
      ChatApi.instance.endCall(req.requestId).catchError((_) {});
    }
    try {
      _web?.runJavaScript('window.appCall && window.appCall.end()');
    } catch (_) {}
    NativeAudio.endCall();
    if (!mounted) return;
    setState(() {
      _phase = CallPhase.ended;
      _endMessage = message;
      _endIsError = isError;
    });
    if (!isError) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    _pulseCtrl.dispose();
    RingService.instance.stop();
    if (_phase != CallPhase.ended) {
      final req = _req;
      if (req != null) {
        ChatApi.instance.endCall(req.requestId).catchError((_) {});
      }
      try {
        _web?.runJavaScript('window.appCall && window.appCall.end()');
      } catch (_) {}
      NativeAudio.endCall();
    }
    super.dispose();
  }

  // ── Billing helpers ───────────────────────────────────────────────────────
  int get _freeLeft => (_freeSeconds - _elapsed).clamp(0, _freeSeconds);

  /// Live cost between polls (never below what the server charged).
  double get _liveCharge {
    final billable = _elapsed - _freeSeconds;
    final live = billable > 0 ? billable * _rate / 60 : 0.0;
    return live > _charged ? live : _charged;
  }

  String _fmt(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  // ── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final astrologer = ref.watch(homeProvider).astrologer;
    final name =
        astrologer.name.isNotEmpty ? astrologer.name : 'Astro Bhushan';

    return PopScope(
      canPop: _phase == CallPhase.ended,
      onPopInvoked: (didPop) {
        if (!didPop) _hangUp();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF1A1A2E),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1x1 hidden WebView: runs the call audio, never seen
              if (_web != null)
                Positioned(
                  left: 0,
                  top: 0,
                  width: 1,
                  height: 1,
                  child: IgnorePointer(child: WebViewWidget(controller: _web!)),
                ),
              switch (_phase) {
                CallPhase.ringing => _buildRinging(name),
                CallPhase.active => _buildActive(name),
                CallPhase.ended => _buildEnded(name),
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar(String name, double size, {bool pulse = false}) {
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.primary.withOpacity(0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.3),
            blurRadius: 24,
            spreadRadius: 4,
          ),
        ],
      ),
      child: ClipOval(child: _InitialAvatar(name: name, size: size)),
    );
    return pulse ? ScaleTransition(scale: _pulseAnim, child: circle) : circle;
  }

  Widget _title(String text, {double size = 24}) => Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      );

  Widget _pill(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontFamily: 'Poppins', fontSize: 12, color: Colors.white),
        ),
      );

  Widget _endButton({double size = 68}) => GestureDetector(
        onTap: _hangUp,
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.danger,
            boxShadow: [
              BoxShadow(
                  color: AppColors.danger, blurRadius: 20, spreadRadius: -4),
            ],
          ),
          child: Icon(Icons.call_end_rounded,
              color: Colors.white, size: size * 0.44),
        ),
      );

  // Call — Ringing
  Widget _buildRinging(String name) {
    return Column(
      children: [
        const Spacer(),
        _avatar(name, 120, pulse: true),
        const SizedBox(height: 24),
        _title(name),
        const SizedBox(height: 8),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('🔔', style: TextStyle(fontSize: 16)),
            SizedBox(width: 8),
            Text('Ringing...',
                style: TextStyle(
                    fontFamily: 'Poppins', fontSize: 14, color: Colors.white70)),
            SizedBox(width: 8),
            Text('🔔', style: TextStyle(fontSize: 16)),
          ],
        ),
        const SizedBox(height: 14),
        _pill(widget.urgent
            ? '⚡ Urgent · ₹${_rate.toStringAsFixed(0)}/min · Auto-cancel 60s'
            : '₹${_rate.toStringAsFixed(0)}/min · First 60 sec free · Auto-cancel 60s'),
        const Spacer(),
        _endButton(),
        const SizedBox(height: 10),
        const Text('Cancel',
            style: TextStyle(
                fontFamily: 'Poppins', fontSize: 12, color: Colors.white70)),
        const SizedBox(height: 40),
      ],
    );
  }

  // Call — Active (Free) / Call — Billing
  Widget _buildActive(String name) {
    final isFree = _freeLeft > 0;
    return Column(
      children: [
        const Spacer(),
        _avatar(name, 100),
        const SizedBox(height: 16),
        _title(name, size: 22),
        const SizedBox(height: 8),
        Text(
          _fmt(_elapsed),
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 42,
            fontWeight: FontWeight.w300,
            color: Colors.white,
            letterSpacing: 4,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Text(
                '₹${_rate.toStringAsFixed(0)}/min · Charged ₹${(isFree ? 0.0 : _liveCharge).toStringAsFixed(2)}',
                style: const TextStyle(
                    fontFamily: 'Poppins', fontSize: 12, color: Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                isFree
                    ? '🟢 Free · ${_freeLeft}s remaining'
                    : 'First $_freeSeconds sec free',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 11,
                  color: isFree
                      ? const Color(0xFF4ade80)
                      : Colors.white.withOpacity(0.45),
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _CallButton(
                icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                label: _muted ? 'Unmute' : 'Mute',
                onTap: _toggleMute,
                active: _muted,
                activeColor: AppColors.warning,
              ),
              _endButton(size: 72),
              _CallButton(
                icon: _speaker ? Icons.volume_up_rounded : Icons.hearing_rounded,
                label: _speaker ? 'Speaker' : 'Earpiece',
                onTap: _toggleSpeaker,
                active: _speaker,
                activeColor: AppColors.success,
              ),
            ],
          ),
        ),
        const SizedBox(height: 48),
      ],
    );
  }

  // Ended / failed
  Widget _buildEnded(String name) {
    return Column(
      children: [
        const Spacer(),
        Text(_endIsError ? '📵' : '📞', style: const TextStyle(fontSize: 48)),
        const SizedBox(height: 16),
        _title(_endIsError ? 'Call failed' : name, size: 22),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            _endMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontFamily: 'Poppins', fontSize: 14, color: Colors.white70),
          ),
        ),
        if (_elapsed > 0) ...[
          const SizedBox(height: 14),
          _pill('Duration ${_fmt(_elapsed)} · Charged ₹${_liveCharge.toStringAsFixed(2)}'),
        ],
        const Spacer(),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Close',
              style: TextStyle(
                  fontFamily: 'Poppins', fontSize: 15, color: Colors.white)),
        ),
        const SizedBox(height: 40),
      ],
    );
  }
}

// ── Initial avatar (letter instead of photo) ──────────────────────────────────
class _InitialAvatar extends StatelessWidget {
  final String name;
  final double size;
  const _InitialAvatar({required this.name, required this.size});

  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withOpacity(0.2),
      ),
      child: Text(
        t.isEmpty ? 'A' : t.substring(0, 1).toUpperCase(),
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
