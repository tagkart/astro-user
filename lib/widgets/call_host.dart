import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../core/app_colors.dart';
import '../core/constants.dart';
import '../core/router.dart';
import '../providers/auth_provider.dart';
import '../providers/call_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/home_provider.dart';
import '../screens/home/home_screen.dart' show AdminAvatar;

/// Opens the full-screen call screen (no-op if it is already open).
void openCallScreen(WidgetRef ref) {
  if (ref.read(callScreenOpenProvider)) return;
  ref.read(routerProvider).push('/call');
}

/// "End call?" question, then ends the call. [context] must be below the
/// app's Navigator (a screen, or the router's navigator context).
Future<void> confirmEndCall(BuildContext context, WidgetRef ref) async {
  final s = ref.read(callProvider);
  if (s.phase != CallPhase.active) {
    ref.read(callProvider.notifier).hangUp();
    return;
  }
  final yes = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: const Text('End Call?'),
      content: Text(
          'Duration: ${formatCallTime(s.elapsed)}\nCharged: ₹${s.liveCharge.toStringAsFixed(2)}'),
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
  if (yes == true) ref.read(callProvider.notifier).hangUp();
}

/// Wraps the whole app (MaterialApp.router builder):
///  - keeps the 1x1 call WebView alive above every screen, so the call audio
///    does not stop when the user leaves the call screen,
///  - shows the "ongoing call" banner at the top of every screen,
///  - does the after-call work once (balance refresh, feedback request,
///    message when the call ended while the call screen was not open).
class CallHost extends ConsumerWidget {
  final Widget child;
  const CallHost({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<CallState>(callProvider, (prev, next) {
      final justEnded =
          prev?.phase != CallPhase.ended && next.phase == CallPhase.ended;
      if (!justEnded) return;
      // New balance + call line in the chat
      if (ref.read(isAuthenticatedProvider)) {
        unawaited(
            ref.read(chatProvider.notifier).refresh().catchError((_) {}));
      }
      // A call that really connected: feedback (once per user)
      if (next.wasConnected) {
        ref.read(callReviewPendingProvider.notifier).state = true;
      }
      // Ended while the call screen was not open (user was using the app):
      // say it, then clear. If the screen is open it shows the message itself.
      if (!ref.read(callScreenOpenProvider)) {
        final ctx = ref.read(routerProvider).routerDelegate.navigatorKey
            .currentContext;
        if (ctx != null && next.endMessage.isNotEmpty) {
          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
            content: Text(next.endMessage),
            backgroundColor:
                next.endIsError ? AppColors.danger : AppColors.primary,
          ));
        }
        Future.microtask(() => ref.read(callProvider.notifier).reset());
      }
    });

    final web = ref.watch(callProvider.select((s) => s.web));
    final live = ref.watch(callProvider.select((s) => s.live));
    final screenOpen = ref.watch(callScreenOpenProvider);
    final showBanner = live && !screenOpen;

    return Stack(
      fit: StackFit.expand,
      children: [
        // The call audio page: 1x1, never seen, but attached so it keeps running
        if (web != null)
          Positioned(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            child: IgnorePointer(
              child: WebViewWidget(key: ValueKey(web), controller: web),
            ),
          ),
        // Keys keep the app's Navigator in place when the banner or the
        // WebView appears / disappears (no rebuild of the screens).
        KeyedSubtree(
          key: const ValueKey('app-root'),
          child: Column(
            children: [
              if (showBanner)
                const SafeArea(
                  key: ValueKey('call-banner'),
                  bottom: false,
                  child: ActiveCallBanner(),
                ),
              Expanded(
                key: const ValueKey('app-body'),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: showBanner,
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Strip at the top of the app during a call: name, time, End. Tap = back to
/// the call screen.
class ActiveCallBanner extends ConsumerWidget {
  const ActiveCallBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(callProvider);
    final astrologer = ref.watch(homeProvider).astrologer;
    const name = AppConstants.astrologerShortName;
    final active = s.phase == CallPhase.active;

    const white = TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        fontFamily: 'Poppins');
    const sub = TextStyle(
        color: Colors.white70,
        fontSize: 11,
        fontFamily: 'Poppins',
        fontFeatures: [FontFeature.tabularFigures()]);

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF8B0D1A), Color(0xFFBB1A2A)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: InkWell(
          onTap: () => openCallScreen(ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                AdminAvatar(
                  imageUrl: astrologer.profileImageUrl,
                  size: 32,
                  showOnlineDot: false,
                  fallbackLabel: 'A',
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name,
                          style: white,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Row(children: [
                        Text(
                            active
                                ? formatCallTime(s.elapsed)
                                : 'Ringing...',
                            style: sub),
                        if (active) ...[
                          const SizedBox(width: 8),
                          Text('₹${s.liveCharge.toStringAsFixed(2)}',
                              style: sub.copyWith(
                                  color: const Color(0xFFFFD700),
                                  fontWeight: FontWeight.w600)),
                        ],
                        const SizedBox(width: 8),
                        if (s.usingMinutes)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF198754),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Minutes left ${formatCallTime(s.minutesLeftNow)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Poppins',
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          )
                        else
                          const Text('Tap to return to call', style: sub),
                      ]),
                    ],
                  ),
                ),
                if (active)
                  // No IconButton here: its tooltip needs an Overlay, and this
                  // banner sits above the app's Navigator (no Overlay).
                  GestureDetector(
                    onTap: () => ref.read(callProvider.notifier).toggleMute(),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                          s.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 20),
                    ),
                  ),
                const SizedBox(width: 2),
                GestureDetector(
                  onTap: () {
                    final ctx = ref
                        .read(routerProvider)
                        .routerDelegate
                        .navigatorKey
                        .currentContext;
                    if (ctx != null) confirmEndCall(ctx, ref);
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.call_end_rounded,
                            color: Colors.white, size: 15),
                        SizedBox(width: 4),
                        Text('End',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Poppins')),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
