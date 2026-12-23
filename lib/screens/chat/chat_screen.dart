import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../api/chat_api.dart';
import '../../core/app_colors.dart';
import '../../core/chat_presence.dart';
import '../../core/app_text_styles.dart';
import '../../core/ring_service.dart';
import '../../models/chat_session.dart';
import '../../models/message.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/home_provider.dart';
import '../../core/constants.dart';
import '../../core/minutes_format.dart';
import '../../widgets/blue_tick.dart';
import '../../providers/call_provider.dart';
import '../../providers/chat_action_provider.dart';
import 'birth_details_sheet.dart';
import 'review_dialog.dart';
import '../home/home_screen.dart' show AdminAvatar;

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();
  bool _wasWaiting = false;
  bool _reviewBusy = false;

  /// Birth details are asked once, before the first chat or call.
  Future<bool> _ensureBirthDetails(ChatSession session) async {
    if (session.hasBirthDetails) return true;
    final name = ref.read(authProvider).user?.name ?? '';
    final saved = await showBirthDetailsSheet(context, name: name);
    if (!saved || !mounted) return false;
    ref.read(chatProvider.notifier).markBirthSaved();
    return true;
  }

  /// Feedback popup after a chat / call (only if the user never gave feedback).
  Future<void> _maybeAskReview() async {
    if (_reviewBusy || !mounted) return;
    _reviewBusy = true;
    try {
      final reviewed = await ChatApi.instance.hasReviewed();
      if (!reviewed && mounted) await showReviewDialog(context);
    } catch (_) {
      // never block the chat because of the popup
    } finally {
      _reviewBusy = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ChatPresence.screenOpen = true;
    ChatPresence.appResumed = true;
    Future.microtask(() async {
      if (ref.read(isAuthenticatedProvider)) {
        await ref.read(chatProvider.notifier).init();
        // Opened from History's "Call again" / "Chat again"
        if (mounted) _runQuickAction();
      }
    });
  }

  /// History "Call again" / "Chat again": open the start sheet right away.
  void _runQuickAction() {
    final action = ref.read(chatQuickActionProvider);
    if (action == null) return;
    ref.read(chatQuickActionProvider.notifier).state = null;
    final s = ref.read(chatProvider).session;
    if (action == 'call') {
      _onCallTap(s);
    } else if (!s.isActive && !s.isWaiting) {
      _showStartChatDialog(s);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ChatPresence.appResumed = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ChatPresence.screenOpen = false;
    // Always stop ring when leaving chat screen
    RingService.instance.stop();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    _inputCtrl.clear();
    await ref.read(chatProvider.notifier).sendText(text);
    _scrollToBottom();
  }

  Future<void> _pickImage() async {
    final xFile =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (xFile != null) {
      await ref.read(chatProvider.notifier).sendImage(File(xFile.path));
      _scrollToBottom();
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx'],
    );
    if (result != null && result.files.single.path != null) {
      await ref
          .read(chatProvider.notifier)
          .sendFile(File(result.files.single.path!));
      _scrollToBottom();
    }
  }

  // ── Start chat confirmation dialog ────────────────────────────────────────
  Future<void> _showStartChatDialog(ChatSession session) async {
    if (!await _ensureBirthDetails(session) || !mounted) return;
    session = ref.read(chatProvider).session;
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _StartChatSheet(
        session: session,
        onStart: (urgent) async {
          Navigator.pop(context);
          final err =
              await ref.read(chatProvider.notifier).startChat(urgent: urgent);
          if (err != null && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(err),
              backgroundColor: AppColors.danger,
            ));
          }
        },
      ),
    );
  }

  // ── Stop chat confirmation ─────────────────────────────────────────────────
  Future<void> _confirmStop() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('End Chat?'),
        content: const Text('Are you sure you want to end this consultation?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('End Chat',
                  style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (yes == true && mounted) {
      await ref.read(chatProvider.notifier).stopChat();
      // Chat stays open: it shows the "Chat session ended · X min · ₹Y" line
      // and the Start Chat button again (same as the website).
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chat ended. You can see it in History.'),
          backgroundColor: AppColors.success,
        ));
      }
    }
  }

  // ── Cancel pending request (waiting → no session) ─────────────────────────
  Future<void> _cancelRequest() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Cancel Request?'),
        content: const Text(
            'Cancel your chat request? The astrologer will stop receiving the notification.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Keep Waiting')),
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Cancel',
                  style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (yes == true && mounted) {
      await ref.read(chatProvider.notifier).cancelRequest();
      // No pop needed — session state changes to idle → screen shows Start Chat
    }
  }

  // ── Call button press ─────────────────────────────────────────────────────
  Future<void> _onCallTap(ChatSession session) async {
    // A call is already going on (minimised): go back to it
    if (ref.read(callProvider).live) {
      GoRouter.of(context).push('/call');
      return;
    }
    if (!await _ensureBirthDetails(session) || !mounted) return;
    session = ref.read(chatProvider).session;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _StartCallSheet(
        session: session,
        onCall: (urgent) async {
          final router = GoRouter.of(context);
          Navigator.pop(context);
          // The call runs in callProvider (rings the astrologer, Ringing →
          // Active (free seconds) → Billing, handles errors: offline, low
          // balance, declined, no answer). The call screen only shows it, and
          // the user can minimise it. After the call (refresh, feedback) is
          // handled globally.
          ref
              .read(callProvider.notifier)
              .start(urgent: urgent, session: session);
          await router.push('/call');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    if (!isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chat')),
        body: _LoginRequiredView(onLogin: () => context.go('/login')),
      );
    }

    final chat = ref.watch(chatProvider);
    final session = chat.session;

    // A call that really connected has ended: ask for feedback, but only once
    // the call screen is closed (a dialog must not land on top of it).
    final reviewPending = ref.watch(callReviewPendingProvider);
    final callScreenOpen = ref.watch(callScreenOpenProvider);
    if (reviewPending && !callScreenOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !ref.read(callReviewPendingProvider)) return;
        ref.read(callReviewPendingProvider.notifier).state = false;
        _maybeAskReview();
      });
    }

    // ── Ring management ───────────────────────────────────────────────────────
    // Start ring when waiting begins, stop when accepted or cancelled
    if (session.isWaiting && !_wasWaiting) {
      _wasWaiting = true;
      RingService.instance.start(onTimeout: () {
        // Auto-stop after 60s — stop chat request too
        if (mounted) {
          ref.read(chatProvider.notifier).stopChat();
        }
      });
    } else if (!session.isWaiting && _wasWaiting) {
      _wasWaiting = false;
      RingService.instance.stop();
    }

    // Error snackbar
    ref.listen<ChatState>(chatProvider, (prev, next) {
      // A running chat just ended (by the user, the astrologer or low balance):
      // ask for feedback. Wait a moment so a late poll answer cannot fool us.
      if (prev != null && prev.session.isActive && !next.session.isActive) {
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted && !ref.read(chatProvider).session.isActive) {
            _maybeAskReview();
          }
        });
      }
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        ref.read(chatProvider.notifier).clearError();
      }
    });

    // Auto scroll on new messages
    if (chat.messages.isNotEmpty) {
      Future.microtask(_scrollToBottom);
    }

    return Scaffold(
      body: Column(
        children: [
          // ── App bar ──────────────────────────────────────────────────
          _ChatAppBar(
            session: session,
            onCallTap: () => _onCallTap(session),
          ),

          // Wallet + Add Fund (same as the website chat page)
          _BalanceStrip(
            session: session,
            onAddFund: () async {
              await context.push('/settings/recharge');
              if (mounted) ref.read(chatProvider.notifier).refresh();
            },
          ),

          // ── Stop banner (active session) ──────────────────────────────
          if (session.isActive)
            _StopBanner(
              session: session,
              onStop: _confirmStop,
              isStopping: chat.isStopping,
            ),

          // ── Waiting banner ────────────────────────────────────────────
          if (session.isWaiting) _WaitingBanner(
            onCancel: _cancelRequest,
            isCancelling: chat.isStopping,
          ),

          // ── Messages ─────────────────────────────────────────────────
          Expanded(
            child: chat.isLoadingSession
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary))
                : Container(
                    color: AppColors.chatBg,
                    child: chat.messages.isEmpty
                        ? _EmptyState(session: session)
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.all(12),
                            itemCount: chat.messages.length,
                            itemBuilder: (_, i) =>
                                _MessageBubble(message: chat.messages[i]),
                          ),
                  ),
          ),

          // ── Bottom: Start Chat button OR input bar ────────────────────
          if (!session.isActive && !session.isWaiting)
            _StartChatBar(
              session: session,
              isStarting: chat.isStarting,
              // Online → normal rate sheet; offline → urgent rate card
              onChat: () => _showStartChatDialog(session),
              onCall: () => _onCallTap(session),
            )
          else if (session.isWaiting)
            _WaitingBar(
              onCancel: _cancelRequest,
              isCancelling: chat.isStopping,
            )
          else
            _InputBar(
              controller: _inputCtrl,
              isSending: chat.isSending,
              onSend: _send,
              onImage: _pickImage,
              onFile: _pickFile,
            ),
        ],
      ),
    );
  }
}

// ── Chat AppBar ───────────────────────────────────────────────────────────────
class _ChatAppBar extends ConsumerWidget {
  final ChatSession session;
  final VoidCallback onCallTap;
  const _ChatAppBar({required this.session, required this.onCallTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final astrologer = ref.watch(homeProvider).astrologer;

    return Container(
      color: AppColors.primary,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        left: 16,
        right: 16,
        bottom: 10,
      ),
      child: Row(
        children: [
          // Admin DP (from homeProvider — same as home card)
          AdminAvatar(
            imageUrl: astrologer.profileImageUrl,
            size: 40,
            isOnline: session.astrologerOnline,
            showOnlineDot: true,
          ),
          const SizedBox(width: 10),
          // Name + status/rate
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                VerifiedName(
                  name: AppConstants.astrologerShortName,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                  show: ref.read(homeProvider).astrologer.isVerified,
                  tickSize: 15,
                ),
                Row(
                  children: [
                    Text(
                      session.astrologerOnline ? '🟢 Online' : '🔴 Offline',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10,
                        color: Colors.white.withOpacity(0.85),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '· Chat ${(!session.astrologerOnline && session.hasUrgentChat) ? session.urgentChatRateLabel : session.chatRateLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10,
                          color: Colors.white.withOpacity(0.85),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Call button
          if (session.callEnabled)
            IconButton(
              icon: const Icon(Icons.phone_in_talk_rounded,
                  color: Colors.white, size: 24),
              tooltip: 'Start Call',
              onPressed: onCallTap,
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) async {
              if (v != 'clear') return;
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear chat?'),
                  content: const Text(
                      'Messages will be removed from your side only.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Clear',
                            style: TextStyle(color: AppColors.danger))),
                  ],
                ),
              );
              if (ok == true) {
                await ref.read(chatProvider.notifier).clearChat();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'clear', child: Text('Clear chat')),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Stop banner ───────────────────────────────────────────────────────────────
class _StopBanner extends StatelessWidget {
  final ChatSession session;
  final VoidCallback onStop;
  final bool isStopping;
  const _StopBanner(
      {required this.session,
      required this.onStop,
      required this.isStopping});

  @override
  Widget build(BuildContext context) {
    final billed = session.billedSeconds;
    final mins = (billed / 60).floor();
    final secs = (billed % 60).floor();
    final timeStr = mins > 0 ? '$mins:${secs.toString().padLeft(2, '0')}' : '00:${secs.toString().padLeft(2, '0')}';

    return Container(
      color: AppColors.textPrimary,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.circle, color: AppColors.danger, size: 10),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Chat live · $timeStr · Charged ₹${session.chargedSoFar.toStringAsFixed(2)} · First 60 sec free',
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: isStopping ? null : onStop,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(20),
              ),
              child: isStopping
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text(
                      'Stop',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Waiting banner ────────────────────────────────────────────────────────────
class _WaitingBanner extends StatelessWidget {
  final VoidCallback onCancel;
  final bool isCancelling;
  const _WaitingBanner({required this.onCancel, required this.isCancelling});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFFFF3CD),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          if (isCancelling)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Color(0xFF856404)),
            )
          else
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Color(0xFF856404)),
            ),
          const SizedBox(width: 8),
          const Text('🔔', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'Chat request sent · Ringing Astro Bhushan ji...',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11,
                color: Color(0xFF856404),
              ),
            ),
          ),
          GestureDetector(
            onTap: isCancelling ? null : onCancel,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(16),
              ),
              child: isCancelling
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text(
                      'Cancel',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final ChatSession session;
  const _EmptyState({required this.session});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🙏', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 12),
          Text('Start your consultation',
              style: AppTextStyles.titleMedium),
          const SizedBox(height: 4),
          Text(
            'First 60 seconds free on every chat & call.\nAfter that, charged per second.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 10),
          Text(
            'Wallet: ₹${session.walletBalance.toStringAsFixed(2)}${session.freeMinSuffix}',
            style: AppTextStyles.bodySmall.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Start Chat Bar (bottom before session starts) ─────────────────────────────
/// Same as the website chat page: Chat (left half) + Call (right half).
/// Offline: buttons are faded and "Astro Bhushan ji is offline" shows above,
/// but they still work — the tap opens the sheet with the Urgent rate card.
class _StartChatBar extends StatelessWidget {
  final ChatSession session;
  final bool isStarting;
  final VoidCallback onChat;
  final VoidCallback onCall;
  const _StartChatBar({
    required this.session,
    required this.isStarting,
    required this.onChat,
    required this.onCall,
  });

  @override
  Widget build(BuildContext context) {
    final online = session.astrologerOnline;
    final showChat = session.chatEnabled;
    final showCall = session.callEnabled;
    final chatRate = (!online && session.hasUrgentChat)
        ? session.urgentChatRateLabel
        : session.chatRateLabel;
    final callRate = (!online && session.hasUrgentCall)
        ? session.urgentCallRateLabel
        : session.callRateLabel;
    final hasUrgent = session.hasUrgentChat || session.hasUrgentCall;

    return Container(
      color: AppColors.cardBg,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Offline notice ───────────────────────────────────────────────
          if (!online) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                      color: AppColors.danger, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                const Flexible(
                  child: Text(
                    'Astro Bhushan ji is offline',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
            if (hasUrgent) ...[
              const SizedBox(height: 2),
              const Text(
                'Tap Chat or Call for urgent consultation',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 10.5,
                    color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 8),
          ],

          if (!showChat && !showCall)
            Text('Chat and call are not available right now.',
                textAlign: TextAlign.center, style: AppTextStyles.bodySmall)
          else
            Row(
              children: [
                if (showChat)
                  Expanded(
                    child: _ConsultButton(
                      icon: Icons.chat_bubble_rounded,
                      label: isStarting ? 'Starting...' : 'Chat',
                      rate: chatRate,
                      color: const Color(0xFFF57C00), // orange
                      faded: !online,
                      loading: isStarting,
                      onTap: isStarting ? null : onChat,
                    ),
                  ),
                if (showChat && showCall) const SizedBox(width: 10),
                if (showCall)
                  Expanded(
                    child: _ConsultButton(
                      icon: Icons.phone_in_talk_rounded,
                      label: 'Call',
                      rate: callRate,
                      color: AppColors.success,
                      faded: !online,
                      onTap: isStarting ? null : onCall,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One half of the Chat | Call bar.
class _ConsultButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String rate;
  final Color color;
  final bool faded;    // astrologer offline: lighter, but still tappable
  final bool loading;
  final VoidCallback? onTap;

  const _ConsultButton({
    required this.icon,
    required this.label,
    required this.rate,
    required this.color,
    required this.faded,
    this.loading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = faded ? color.withOpacity(0.45) : color;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        )),
                    Text(rate,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10,
                          color: Colors.white.withOpacity(0.9),
                        )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Waiting bar ───────────────────────────────────────────────────────────────
class _WaitingBar extends StatelessWidget {
  final VoidCallback onCancel;
  final bool isCancelling;
  const _WaitingBar({required this.onCancel, required this.isCancelling});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cardBg,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Text('Waiting for astrologer to accept...',
                  style: AppTextStyles.bodyMedium),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'You are not charged until the chat starts.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: isCancelling ? null : onCancel,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.danger),
                foregroundColor: AppColors.danger,
              ),
              icon: isCancelling
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.danger))
                  : const Icon(Icons.cancel_outlined, size: 18),
              label: Text(isCancelling ? 'Cancelling...' : 'Cancel Request'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Input bar (active session) ─────────────────────────────────────────────────
class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;
  final VoidCallback onImage;
  final VoidCallback onFile;

  const _InputBar({
    required this.controller,
    required this.isSending,
    required this.onSend,
    required this.onImage,
    required this.onFile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cardBg,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          // Image attach
          IconButton(
            icon: const Icon(Icons.image_outlined, color: AppColors.primary),
            onPressed: onImage,
            tooltip: 'Send Image',
          ),
          // PDF attach
          IconButton(
            icon: const Icon(Icons.attach_file_rounded,
                color: AppColors.primary),
            onPressed: onFile,
            tooltip: 'Send PDF/File',
          ),
          // Text input
          Expanded(
            child: TextField(
              controller: controller,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: 'Type a message...',
                filled: true,
                fillColor: AppColors.background,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Send button
          GestureDetector(
            onTap: isSending ? null : onSend,
            child: Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary,
              ),
              child: isSending
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded,
                      color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Message bubble ────────────────────────────────────────────────────────────
class _MessageBubble extends StatelessWidget {
  final Message message;
  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    // System messages are always centered
    if (message.isSystem) {
      final hasRec = message.type == 'call' &&
          message.recordingUrl != null &&
          message.recordingExpiresIn > 0;
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  message.text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 11,
                    color: Color(0xFF555555),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
              if (hasRec) ...[
                const SizedBox(height: 6),
                _RecordingPlayer(message: message),
              ],
            ],
          ),
        ),
      );
    }

    final isAstro = message.isFromAstrologer;
    final isImage = message.type == 'image';
    final isFile = message.type == 'file';
    final timeStr =
        '${message.createdAt.hour.toString().padLeft(2, '0')}:${message.createdAt.minute.toString().padLeft(2, '0')}';

    return Align(
      alignment: isAstro ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: isAstro ? AppColors.astrologerBubble : AppColors.userBubble,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: Radius.circular(isAstro ? 2 : 12),
            bottomRight: Radius.circular(isAstro ? 12 : 2),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: isImage && message.fileUrl != null
            ? _ImageBubble(url: message.fileUrl!, isAstro: isAstro)
            : isFile && message.fileUrl != null
                ? _FileBubble(
                            url: message.fileUrl!,
                            name: message.fileName,
                            isAstro: isAstro)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    // IntrinsicWidth: the bubble is as wide as its text
                    // ("hi" = small bubble), up to 75% of the screen.
                    child: IntrinsicWidth(
                     child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          message.text,
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 13,
                            color: isAstro
                                ? Colors.white
                                : AppColors.textPrimary,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              timeStr,
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 9,
                                color: isAstro
                                    ? Colors.white.withOpacity(0.6)
                                    : AppColors.textSecondary,
                              ),
                            ),
                            // Show read-receipt ticks only for user's own messages
                            if (!isAstro) ...[
                              const SizedBox(width: 3),
                              Icon(
                                message.isRead
                                    ? Icons.done_all   // seen (blue-ish)
                                    : Icons.done,      // delivered / sent
                                size: 13,
                                color: message.isRead
                                    ? const Color(0xFF4FC3F7) // light blue = seen
                                    : AppColors.textSecondary,
                              ),
                            ],
                          ],
                        ),
                      ],
                     ),
                    ),
                  ),
      ),
    );
  }
}

class _ImageBubble extends StatelessWidget {
  final String url;
  final bool isAstro;
  const _ImageBubble({required this.url, required this.isAstro});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Tap → full-screen image (zoom with pinch / double tap)
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => _FullScreenImage(url: url),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          url,
          width: 220,
          fit: BoxFit.cover,
          loadingBuilder: (_, child, progress) => progress == null
              ? child
              : const SizedBox(
                  width: 220,
                  height: 160,
                  child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.primary),
                  ),
                ),
          errorBuilder: (_, __, ___) => const Padding(
            padding: EdgeInsets.all(12),
            child: Icon(Icons.broken_image_rounded,
                color: AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}

/// Full-screen chat image: black background, pinch / double-tap to zoom,
/// close button and Android back to return to the chat.
class _FullScreenImage extends StatefulWidget {
  final String url;
  const _FullScreenImage({required this.url});

  @override
  State<_FullScreenImage> createState() => _FullScreenImageState();
}

class _FullScreenImageState extends State<_FullScreenImage> {
  final _zoom = TransformationController();
  TapDownDetails? _tap;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_zoom.value.getMaxScaleOnAxis() > 1.01) {
      _zoom.value = Matrix4.identity();
      return;
    }
    final p = _tap?.localPosition ?? Offset.zero;
    const s = 2.5;
    _zoom.value = Matrix4.identity()
      ..translate(-p.dx * (s - 1), -p.dy * (s - 1))
      ..scale(s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: GestureDetector(
        onDoubleTapDown: (d) => _tap = d,
        onDoubleTap: _toggleZoom,
        child: SizedBox.expand(
          child: InteractiveViewer(
            transformationController: _zoom,
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Image.network(
                widget.url,
                fit: BoxFit.contain,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const CircularProgressIndicator(color: Colors.white),
                errorBuilder: (_, __, ___) => const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.broken_image_rounded,
                        color: Colors.white54, size: 56),
                    SizedBox(height: 8),
                    Text('Image could not be loaded',
                        style: TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FileBubble extends StatelessWidget {
  final String url;
  final String? name; // original file name (else taken from the link)
  final bool isAstro;
  const _FileBubble({required this.url, this.name, required this.isAstro});

  @override
  Widget build(BuildContext context) {
    final label = (name != null && name!.trim().isNotEmpty)
        ? name!.trim()
        : url.split('/').last;
    return GestureDetector(
      onTap: () => launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.picture_as_pdf_rounded,
                color: isAstro ? Colors.white : AppColors.primary,
                size: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isAstro ? Colors.white : AppColors.primary,
                  decoration: TextDecoration.underline,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Start Chat bottom sheet ───────────────────────────────────────────────────
class _StartChatSheet extends StatelessWidget {
  final ChatSession session;
  final Function(bool urgent) onStart;
  const _StartChatSheet({required this.session, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Icon(Icons.chat_bubble_rounded, color: AppColors.primary),
            const SizedBox(width: 10),
            Text('Start Chat',
                style: AppTextStyles.titleLarge),
          ]),
          const SizedBox(height: 4),
          Text(
            'First 60 seconds free. After that, charged per second.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 16),

          // ── ONLINE: only Normal Chat ──────────────────────────────────
          if (session.astrologerOnline)
            _ConsultOption(
              label: 'Chat',
              sublabel: 'Astrologer online · connect instantly',
              rate: session.chatRateLabel,
              icon: Icons.chat_bubble_outline_rounded,
              onTap: () => onStart(false),
              enabled: session.chatEnabled && session.canStart,
            )
          // ── OFFLINE: only Urgent Chat (with urgent rate) ──────────────
          else if (session.hasUrgentChat)
            _ConsultOption(
              label: '⚡ Urgent Chat',
              sublabel: 'Astrologer offline · urgent rate applies',
              rate: session.urgentChatRateLabel,
              icon: Icons.bolt_rounded,
              onTap: () => onStart(true),
              enabled: session.canStart,
              isUrgent: true,
            )
          // ── OFFLINE + no urgent configured ─────────────────────────────
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.do_not_disturb_on_outlined,
                      size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Astrologer is offline. Urgent chat is not available right now. Please try again later.',
                      style: AppTextStyles.bodySmall,
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined,
                    size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Wallet Balance: ₹${session.walletBalance.toStringAsFixed(2)}${session.freeMinSuffix}',
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          if (!session.canStart) ...[
            const SizedBox(height: 8),
            Text(
              'Insufficient balance. Minimum ₹${session.minBalanceToStart.toStringAsFixed(0)} or ${session.minMinutesToStart} min required.',
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Start Call bottom sheet ───────────────────────────────────────────────────
class _StartCallSheet extends StatelessWidget {
  final ChatSession session;
  final Future<void> Function(bool urgent) onCall;
  const _StartCallSheet({required this.session, required this.onCall});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Icon(Icons.phone_in_talk_rounded, color: AppColors.primary),
            const SizedBox(width: 10),
            Text('Start Call', style: AppTextStyles.titleLarge),
          ]),
          const SizedBox(height: 4),
          Text(
            'First 60 seconds free. After that, charged per second.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 16),

          // ── ONLINE: only Normal Call ───────────────────────────────────
          if (session.astrologerOnline)
            _ConsultOption(
              label: 'Normal Call',
              sublabel: 'Astrologer online · connect instantly',
              rate: session.callRateLabel,
              icon: Icons.phone_rounded,
              onTap: () => onCall(false),
              enabled: session.callEnabled && session.canStart,
            )
          // ── OFFLINE: only Urgent Call (with urgent rate) ───────────────
          else if (session.hasUrgentCall)
            _ConsultOption(
              label: '⚡ Urgent Call',
              sublabel: 'Astrologer offline · urgent rate applies',
              rate: session.urgentCallRateLabel,
              icon: Icons.bolt_rounded,
              onTap: () => onCall(true),
              enabled: session.canStart,
              isUrgent: true,
            )
          // ── OFFLINE + no urgent configured ─────────────────────────────
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.do_not_disturb_on_outlined,
                      size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Astrologer is offline. Urgent call is not available right now. Please try again later.',
                      style: AppTextStyles.bodySmall,
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              const Icon(Icons.account_balance_wallet_outlined,
                  size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Wallet: ₹${session.walletBalance.toStringAsFixed(2)}${session.freeMinSuffix}',
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
          if (!session.canStart) ...[
            const SizedBox(height: 8),
            Text(
              'Insufficient balance. Minimum ₹${session.minBalanceToStart.toStringAsFixed(0)} or ${session.minMinutesToStart} min required.',
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Consult option tile ───────────────────────────────────────────────────────
class _ConsultOption extends StatelessWidget {
  final String label;
  final String sublabel;
  final String rate;
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;
  final bool isUrgent;

  const _ConsultOption({
    required this.label,
    required this.sublabel,
    required this.rate,
    required this.icon,
    required this.onTap,
    this.enabled = true,
    this.isUrgent = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = isUrgent ? AppColors.warning : AppColors.primary;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.5,
        duration: const Duration(milliseconds: 200),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isUrgent
                ? const Color(0xFFFFF8E7)
                : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withOpacity(0.12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: AppTextStyles.bodyMedium
                            .copyWith(fontWeight: FontWeight.w700)),
                    Text(sublabel, style: AppTextStyles.bodySmall),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    rate,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  Text('per min',
                      style: AppTextStyles.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Login required ────────────────────────────────────────────────────────────
class _LoginRequiredView extends StatelessWidget {
  final VoidCallback onLogin;
  const _LoginRequiredView({required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline_rounded,
                size: 56, color: AppColors.primary),
            const SizedBox(height: 16),
            Text('Login Required', style: AppTextStyles.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Please login to chat with Astro Bhushan.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium
                  .copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 180,
              child: ElevatedButton(
                  onPressed: onLogin, child: const Text('Login')),
            ),
          ],
        ),
      ),
    );
  }
}

// -- Balance strip: wallet + minutes + Add Fund ------------------------------
class _BalanceStrip extends StatelessWidget {
  final ChatSession session;
  final VoidCallback onAddFund;
  const _BalanceStrip({required this.session, required this.onAddFund});

  @override
  Widget build(BuildContext context) {
    // Minutes are always shown, also "0 min"
    final minsText = minutesText(session.freeSeconds);
    return Container(
      color: AppColors.primaryLight,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          const Icon(Icons.account_balance_wallet_outlined,
              size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            '\u20B9${session.walletBalance.toStringAsFixed(2)}',
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.hourglass_bottom_rounded,
                      size: 11, color: AppColors.success),
                  const SizedBox(width: 3),
                  Text(
                    minsText,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Spacer(),
          GestureDetector(
            onTap: onAddFund,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_circle_outline, size: 14, color: Colors.white),
                  SizedBox(width: 4),
                  Text(
                    'Add Fund',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Call Recording Player ─────────────────────────────────────────────────────
/// In-app, stream-only player under the "Audio call ended" line. The URL is a
/// signed, expiring link from the server; the file is never offered for
/// download or opened in an external browser.
class _RecordingPlayer extends StatefulWidget {
  final Message message;
  const _RecordingPlayer({required this.message});

  @override
  State<_RecordingPlayer> createState() => _RecordingPlayerState();
}

class _RecordingPlayerState extends State<_RecordingPlayer> {
  final AudioPlayer _player = AudioPlayer();
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration _total = Duration.zero;
  bool _loading = false;
  String? _error;
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _total = Duration(seconds: widget.message.recordingDuration);
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _state = s);
    }));
    _subs.add(_player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _pos = p);
    }));
    _subs.add(_player.onDurationChanged.listen((d) {
      if (mounted && d.inMilliseconds > 0) setState(() => _total = d);
    }));
    _subs.add(_player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _pos = Duration.zero);
    }));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_state == PlayerState.playing) {
      await _player.pause();
      return;
    }
    final url = widget.message.recordingUrl;
    if (url == null || url.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.play(UrlSource(url));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not play. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final exp = widget.message.recordingExpiresIn;
    final playing = _state == PlayerState.playing;
    final progress = (_total.inMilliseconds > 0)
        ? (_pos.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 32),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: _loading ? null : _toggle,
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(9),
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 22),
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
                      _total.inSeconds > 0
                          ? '${_fmt(_pos)} / ${_fmt(_total)}'
                          : _fmt(_pos),
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: AppColors.primary.withOpacity(0.15),
                    valueColor:
                        const AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ),
                const SizedBox(height: 3),
                if (widget.message.recordingTime.isNotEmpty && _error == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      widget.message.recordingTime,
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                Text(
                  _error ??
                      'Available for $exp more day${exp == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 10.5,
                    color: _error != null
                        ? AppColors.danger
                        : AppColors.textHint,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
