import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../api/chat_api.dart';
import '../core/constants.dart';
import '../core/native_audio.dart';
import '../core/ring_service.dart';
import '../models/chat_session.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// The user's voice call. It lives HERE (not in the call screen), so the call
// keeps going when the user minimises the call screen and uses other screens;
// a banner at the top of the app brings them back (same as the admin app).
//
//  1. Ringing : request_call.php rings the astrologer, ring.mp3 plays,
//               auto-cancel after 60 s.
//  2. Poll    : call_status.php every 2 s -> accepted / declined / ended.
//               The poll is also the billing heartbeat (live seconds, free
//               seconds, amount charged come from the server).
//  3. Active  : joins the ZEGO room inside a hidden WebView (app_call.html).
//               The WebView is hosted by CallHost (app level), not by a screen.
//  4. End     : end_call.php charges the last seconds (or stops the admin's
//               ring if it was never answered).
// ═══════════════════════════════════════════════════════════════════════════════

enum CallPhase { idle, ringing, active, ended }

class CallState {
  final CallPhase phase;
  final bool urgent;
  final String endMessage;
  final bool endIsError;
  final int elapsed;
  final double charged;
  final int freeSeconds;
  final double rate;

  /// Minutes wallet the user had when this call started (seconds): used + left.
  final int minutesTotal;
  final bool muted;
  final bool speaker;

  /// True once the astrologer really answered (used to ask for feedback).
  final bool wasConnected;

  /// Hidden WebView running the ZEGO web engine (hosted by CallHost).
  final WebViewController? web;

  const CallState({
    this.phase = CallPhase.idle,
    this.urgent = false,
    this.endMessage = '',
    this.endIsError = false,
    this.elapsed = 0,
    this.charged = 0,
    this.freeSeconds = 60,
    this.rate = 0,
    this.minutesTotal = 0,
    this.muted = false,
    this.speaker = false,
    this.wasConnected = false,
    this.web,
  });

  /// Ringing or connected: a call is in progress.
  bool get live => phase == CallPhase.ringing || phase == CallPhase.active;

  int get freeLeft => (freeSeconds - elapsed).clamp(0, freeSeconds).toInt();

  /// Seconds after the free time.
  int get _billable => elapsed > freeSeconds ? elapsed - freeSeconds : 0;

  /// Minutes wallet used so far / left (counts down every second).
  int get minutesUsedNow => _billable < minutesTotal ? _billable : minutesTotal;
  int get minutesLeftNow => minutesTotal - minutesUsedNow;

  /// Free time is over and the Minutes wallet is paying: charged stays Rs 0.
  bool get usingMinutes => freeLeft == 0 && minutesTotal > 0 && minutesLeftNow > 0;

  /// Wallet MONEY charged: starts only after the free time and the Minutes.
  /// Live between polls (never below what the server charged).
  double get liveCharge {
    final paidSeconds = _billable - minutesTotal;
    final l = paidSeconds > 0 ? paidSeconds * rate / 60 : 0.0;
    return l > charged ? l : charged;
  }

  CallState copyWith({
    CallPhase? phase,
    String? endMessage,
    bool? endIsError,
    int? elapsed,
    double? charged,
    int? freeSeconds,
    double? rate,
    int? minutesTotal,
    bool? muted,
    bool? speaker,
    bool? wasConnected,
    WebViewController? web,
  }) =>
      CallState(
        phase: phase ?? this.phase,
        urgent: urgent,
        endMessage: endMessage ?? this.endMessage,
        endIsError: endIsError ?? this.endIsError,
        elapsed: elapsed ?? this.elapsed,
        charged: charged ?? this.charged,
        freeSeconds: freeSeconds ?? this.freeSeconds,
        rate: rate ?? this.rate,
        minutesTotal: minutesTotal ?? this.minutesTotal,
        muted: muted ?? this.muted,
        speaker: speaker ?? this.speaker,
        wasConnected: wasConnected ?? this.wasConnected,
        web: web ?? this.web,
      );
}

/// "mm:ss"
String formatCallTime(int s) =>
    '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

class CallNotifier extends StateNotifier<CallState> {
  CallNotifier() : super(const CallState());

  CallRequest? _req;
  Timer? _pollTimer;
  Timer? _tickTimer;
  bool _polling = false;
  bool _engineStarted = false;
  CallStatus? _joinInfo;

  /// Bumped for every new call, so late answers of an old call are ignored.
  int _gen = 0;

  bool _ok(int gen) => gen == _gen && state.live;

  /// The call finished and is only waiting to be cleared.
  bool get hasEnded => state.phase == CallPhase.ended;

  // ── 1. Ring the astrologer ────────────────────────────────────────────────
  Future<void> start({
    required bool urgent,
    required ChatSession session,
  }) async {
    if (state.live) return; // already calling: just show the call screen
    final gen = ++_gen;
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    _req = null;
    _engineStarted = false;
    _joinInfo = null;
    _polling = false;
    state = CallState(
      phase: CallPhase.ringing,
      urgent: urgent,
      rate: urgent
          ? session.urgentCallRatePerMinute
          : session.callRatePerMinute,
    );

    // The mic must be allowed before ZEGO opens it (else NotAllowedError)
    final mic = await Permission.microphone.request();
    if (!_ok(gen)) return;
    if (!mic.isGranted) {
      finish('Microphone permission is needed for calls. '
          'Please allow it in Settings → Apps → Astro Bhushan → Permissions.',
          isError: true);
      return;
    }

    RingService.instance.start(onTimeout: () {
      if (_ok(gen) && state.phase == CallPhase.ringing) {
        finish('No answer. Please try again in a little while.');
      }
    });

    try {
      final req = await ChatApi.instance.requestCall(urgent: urgent);
      // The user cancelled while the request was in flight:
      // close it so the admin phone stops ringing.
      if (!_ok(gen)) {
        if (req.requestId > 0) {
          ChatApi.instance.endCall(req.requestId).catchError((_) {});
        }
        return;
      }
      if (req.requestId <= 0) {
        finish('Could not start the call. Please try again.', isError: true);
        return;
      }
      _req = req;
      _pollTimer = Timer.periodic(
          const Duration(seconds: 2), (_) => _pollStatus(gen));
    } catch (e) {
      // Server message: offline, low balance, call switched off...
      if (gen == _gen) finish(e.toString(), isError: true);
    }
  }

  // ── 2. Poll the call ──────────────────────────────────────────────────────
  Future<void> _pollStatus(int gen) async {
    final req = _req;
    if (req == null || _polling || !_ok(gen)) return;
    _polling = true;
    CallStatus? fetched;
    try {
      fetched = await ChatApi.instance.callStatus(req.requestId);
    } catch (_) {
      fetched = null; // network blip: try again next tick
    }
    _polling = false;
    final st = fetched;
    if (st == null || !_ok(gen)) return;

    if (st.isAccepted) {
      if (state.phase == CallPhase.ringing) {
        RingService.instance.stop();
        state = state.copyWith(phase: CallPhase.active, wasConnected: true);
        _joinRoom(st, gen);
        // Smooth 1 s timer between polls; each poll corrects it
        _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (_ok(gen) && state.phase == CallPhase.active) {
            state = state.copyWith(elapsed: state.elapsed + 1);
          }
        });
      }
      state = state.copyWith(
        elapsed: st.elapsedSeconds,
        charged: st.totalCharged,
        freeSeconds: st.freeSeconds,
        rate: st.ratePerMinute > 0 ? st.ratePerMinute : null,
        // Minutes the user had at the start of the call (used + left)
        minutesTotal: st.minutesUsed + st.minutesLeft,
      );
      return;
    }

    if (st.isRinging) return;

    // Call is over
    if (state.phase == CallPhase.ringing) {
      finish(st.status == 'declined'
          ? 'Astrologer is unavailable right now. Please try again later.'
          : 'Call was not answered.');
    } else {
      if (st.totalCharged > 0) {
        state = state.copyWith(charged: st.totalCharged);
      }
      finish(st.reason == 'low_balance'
          ? 'Call ended — wallet balance is over. Please recharge.'
          : 'Call ended.');
    }
  }

  // ── 3. Join the ZEGO room (hidden WebView) ────────────────────────────────
  Future<void> _joinRoom(CallStatus st, int gen) async {
    _joinInfo = st;
    // Communication mode BEFORE the page asks for the mic
    await NativeAudio.startCall();
    if (!_ok(gen)) return;

    final c = WebViewController(
      // Grant the page's getUserMedia({audio:true}) request
      onPermissionRequest: (request) => request.grant(),
    );
    c.setJavaScriptMode(JavaScriptMode.unrestricted);
    c.setBackgroundColor(Colors.transparent);
    c.addJavaScriptChannel('AstroCall',
        onMessageReceived: (m) => _onPageMessage(m.message, gen));
    c.setNavigationDelegate(NavigationDelegate(
      onWebResourceError: (e) {
        if (e.isForMainFrame ?? true) {
          if (_ok(gen)) {
            finish('Call audio could not load (${e.description}).',
                isError: true);
          }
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
    state = state.copyWith(web: c);
  }

  void _onPageMessage(String raw, int gen) {
    if (!_ok(gen)) return;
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
            if (_ok(gen) && state.phase == CallPhase.active) {
              NativeAudio.setSpeaker(state.speaker);
            }
          });
        }
      case 'remoteLeft':
        finish('Call ended by the astrologer.');
      case 'error':
        finish('Audio connect failed: ${msg['message'] ?? 'unknown error'}',
            isError: true);
      case 'log':
        debugPrint('[CallPage] ${msg['message']}');
    }
  }

  void _startEngine() {
    final c = state.web;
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
  void toggleMute() {
    final m = !state.muted;
    state = state.copyWith(muted: m);
    state.web?.runJavaScript('window.appCall && window.appCall.setMute($m)');
  }

  void toggleSpeaker() {
    final s = !state.speaker;
    state = state.copyWith(speaker: s);
    NativeAudio.setSpeaker(s);
  }

  /// End (active) or cancel (ringing) the call.
  void hangUp() => finish(
      state.phase == CallPhase.active ? 'Call ended.' : 'Call cancelled.');

  // ── 4. End ────────────────────────────────────────────────────────────────
  void finish(String message, {bool isError = false}) {
    if (!state.live) return;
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
      state.web?.runJavaScript('window.appCall && window.appCall.end()');
    } catch (_) {}
    NativeAudio.endCall();
    state = state.copyWith(
      phase: CallPhase.ended,
      endMessage: message,
      endIsError: isError,
    );
  }

  /// Call finished and its message was shown: back to "no call".
  /// Also removes the hidden WebView.
  void reset() {
    if (state.live) return;
    _gen++;
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    _req = null;
    _engineStarted = false;
    _joinInfo = null;
    state = const CallState();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }
}

final callProvider =
    StateNotifierProvider<CallNotifier, CallState>((ref) => CallNotifier());

/// True while the full-screen call screen is on screen (the top banner hides).
final callScreenOpenProvider = StateProvider<bool>((_) => false);

/// Set when a connected call ended: the chat screen asks for feedback once the
/// call screen is closed.
final callReviewPendingProvider = StateProvider<bool>((_) => false);
