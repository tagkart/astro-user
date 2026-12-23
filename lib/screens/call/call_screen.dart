import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../widgets/blue_tick.dart';
import '../../core/minutes_format.dart';
import '../../providers/call_provider.dart';
import '../../providers/home_provider.dart';
import '../../widgets/call_host.dart';
import '../home/home_screen.dart' show AdminAvatar;

// ═══════════════════════════════════════════════════════════════════════════════
// Call screen: only the UI. The call itself (ringing, poll, billing, the ZEGO
// WebView) lives in callProvider, so leaving this screen does NOT end the call:
//
//  - Full screen: the phone's status and navigation bars are hidden
//    (swipe from the edge to show them for a moment).
//  - Back / "Minimise" while the call is live: the screen closes, the call
//    goes on and a banner at the top of the app (name, time, End) brings the
//    user back here. While the phone is still ringing, Back cancels the call.
//  - Calls are started from the chat screen: callProvider.start(...).
// ═══════════════════════════════════════════════════════════════════════════════

/// Green used for free time and the Minutes wallet on the call screen.
const _minutesGreen = Color(0xFF4ADE80);

class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;
  late final StateController<bool> _openCtrl;
  late final CallNotifier _calls;
  bool _closing = false;
  bool _autoCloseSet = false;
  Timer? _autoCloseTimer;

  @override
  void initState() {
    super.initState();
    _openCtrl = ref.read(callScreenOpenProvider.notifier);
    _calls = ref.read(callProvider.notifier);

    // Full screen: hide the phone's bottom navigation bar (and status bar)
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.95, end: 1.08).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openCtrl.state = true;
      final s = ref.read(callProvider);
      // Opened with no call (e.g. the app was rebuilt): nothing to show
      if (s.phase == CallPhase.idle) _close();
      if (s.phase == CallPhase.ended && !s.endIsError) _scheduleAutoClose();
    });
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _pulseCtrl.dispose();
    // Back to the normal phone bars
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
        overlays: SystemUiOverlay.values);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
    ));
    final open = _openCtrl;
    final calls = _calls;
    Future.microtask(() {
      if (open.mounted) open.state = false;
      // The call ended and its message was shown here: clear it
      if (calls.mounted && calls.hasEnded) calls.reset();
    });
    super.dispose();
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  /// A normal end: show the message for 3 seconds, then close.
  void _scheduleAutoClose() {
    if (_autoCloseSet) return;
    _autoCloseSet = true;
    _autoCloseTimer = Timer(const Duration(seconds: 3), _close);
  }

  Future<void> _hangUp() => confirmEndCall(context, ref);

  // ── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(callProvider);
    ref.watch(homeProvider); // rebuild when the astrologer photo arrives
    const name = AppConstants.astrologerShortName;

    ref.listen<CallState>(callProvider, (prev, next) {
      if (prev?.phase != CallPhase.ended &&
          next.phase == CallPhase.ended &&
          !next.endIsError) {
        _scheduleAutoClose();
      }
      if (next.phase == CallPhase.idle) _close();
    });

    return PopScope(
      // Live call: Back = minimise (the call goes on). Ringing: Back = cancel.
      canPop: s.phase != CallPhase.ringing,
      onPopInvoked: (didPop) {
        if (!didPop) _hangUp();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF1A1A2E),
        body: SafeArea(
          child: switch (s.phase) {
            CallPhase.ringing => _buildRinging(s, name),
            CallPhase.active => _buildActive(s, name),
            CallPhase.ended => _buildEnded(s, name),
            CallPhase.idle => const SizedBox.shrink(),
          },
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
      // The astrologer's photo (admin DP, or the one shipped with the app)
      child: ClipOval(
        child: AdminAvatar(
          imageUrl: ref.read(homeProvider).astrologer.profileImageUrl,
          size: size,
          showOnlineDot: false,
          fallbackLabel: 'A',
        ),
      ),
    );
    return pulse ? ScaleTransition(scale: _pulseAnim, child: circle) : circle;
  }

  Widget _title(String text, {double size = 24, bool verified = false}) =>
      Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
        Flexible(child: Text(text, textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Poppins', fontSize: size, fontWeight: FontWeight.w700, color: Colors.white))),
        if(verified)...[const SizedBox(width:5), const BlueTick(size: 18)],
      ]);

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
  Widget _buildRinging(CallState s, String name) {
    return Column(
      children: [
        const Spacer(),
        _avatar(name, 120, pulse: true),
        const SizedBox(height: 24),
        _title(name, verified: ref.read(homeProvider).astrologer.isVerified),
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
        _pill(s.urgent
            ? '⚡ Urgent · ₹${s.rate.toStringAsFixed(0)}/min · Auto-cancel 60s'
            : '₹${s.rate.toStringAsFixed(0)}/min · First 60 sec free · Auto-cancel 60s'),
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
  Widget _buildActive(CallState s, String name) {
    final isFree = s.freeLeft > 0;
    return Column(
      children: [
        // Minimise: the call goes on, a banner shows at the top of the app
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.keyboard_arrow_down_rounded,
                color: Colors.white70),
            label: const Text('Minimise',
                style: TextStyle(
                    fontFamily: 'Poppins', fontSize: 12, color: Colors.white70)),
          ),
        ),
        const Spacer(),
        _avatar(name, 100),
        const SizedBox(height: 16),
        _title(name, size: 22, verified: ref.read(homeProvider).astrologer.isVerified),
        const SizedBox(height: 8),
        Text(
          formatCallTime(s.elapsed),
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
                '₹${s.rate.toStringAsFixed(0)}/min · Charged ₹${(isFree ? 0.0 : s.liveCharge).toStringAsFixed(2)}',
                style: const TextStyle(
                    fontFamily: 'Poppins', fontSize: 12, color: Colors.white),
              ),
              const SizedBox(height: 2),
              // Order of payment: free time -> Minutes (green, counting down,
              // Charged stays Rs 0) -> wallet money (Charged counts up).
              if (isFree) ...[
                Text(
                  '🟢 Free · ${s.freeLeft}s remaining',
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 11,
                    color: _minutesGreen,
                  ),
                ),
                if (s.minutesTotal > 0)
                  Text(
                    'Then Minutes: ${minutesText(s.minutesTotal)}',
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11,
                      color: _minutesGreen,
                    ),
                  ),
              ] else if (s.usingMinutes)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hourglass_bottom_rounded,
                        size: 13, color: _minutesGreen),
                    const SizedBox(width: 4),
                    Text(
                      'Minutes left · ${minutesText(s.minutesLeftNow)}',
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _minutesGreen,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  s.minutesTotal > 0
                      ? 'Minutes used up · wallet is charging'
                      : 'First ${s.freeSeconds} sec free',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 11,
                    color: Colors.white.withOpacity(0.55),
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
                icon: s.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                label: s.muted ? 'Unmute' : 'Mute',
                onTap: _calls.toggleMute,
                active: s.muted,
                activeColor: AppColors.warning,
              ),
              _endButton(size: 72),
              _CallButton(
                icon:
                    s.speaker ? Icons.volume_up_rounded : Icons.hearing_rounded,
                label: s.speaker ? 'Speaker' : 'Earpiece',
                onTap: _calls.toggleSpeaker,
                active: s.speaker,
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
  Widget _buildEnded(CallState s, String name) {
    return Column(
      children: [
        const Spacer(),
        Text(s.endIsError ? '📵' : '📞', style: const TextStyle(fontSize: 48)),
        const SizedBox(height: 16),
        _title(s.endIsError ? 'Call failed' : name, size: 22),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            s.endMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontFamily: 'Poppins', fontSize: 14, color: Colors.white70),
          ),
        ),
        if (s.elapsed > 0) ...[
          const SizedBox(height: 14),
          _pill(
              'Duration ${formatCallTime(s.elapsed)} · Charged ₹${s.liveCharge.toStringAsFixed(2)}'),
        ],
        const Spacer(),
        TextButton(
          onPressed: _close,
          child: const Text('Close',
              style: TextStyle(
                  fontFamily: 'Poppins', fontSize: 15, color: Colors.white)),
        ),
        const SizedBox(height: 40),
      ],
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
