import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../core/constants.dart';
import '../../core/ring_service.dart';
import '../../models/chat_session.dart';
import '../../models/message.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/home_provider.dart';
import '../home/home_screen.dart' show AdminAvatar;

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();
  bool _wasWaiting = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ref.read(isAuthenticatedProvider)) {
        ref.read(chatProvider.notifier).init();
      }
    });
  }

  @override
  void dispose() {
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
      builder: (_) => AlertDialog(
        title: const Text('End Chat?'),
        content: const Text('Are you sure you want to end this consultation?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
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
      builder: (_) => AlertDialog(
        title: const Text('Cancel Request?'),
        content: const Text(
            'Cancel your chat request? The astrologer will stop receiving the notification.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep Waiting')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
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
  void _onCallTap(ChatSession session) {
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
          // The call screen rings the astrologer, shows Ringing → Active
          // (free seconds) → Billing, and handles errors (offline, low
          // balance, declined, no answer).
          await router.push('/call', extra: {
            'urgent': urgent,
            'session': session,
          });
          // Back from the call: refresh wallet + show the call log line
          if (mounted) ref.read(chatProvider.notifier).refresh();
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
              onTap: () => _showStartChatDialog(session),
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
                Text(
                  astrologer.name.isNotEmpty
                      ? astrologer.name
                      : 'Astro Bhushan',
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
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
                    Text(
                      '· Chat ${(!session.astrologerOnline && session.hasUrgentChat) ? session.urgentChatRateLabel : session.chatRateLabel}',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10,
                        color: Colors.white.withOpacity(0.85),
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
            'Wallet: ₹${session.walletBalance.toStringAsFixed(2)}',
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
class _StartChatBar extends StatelessWidget {
  final ChatSession session;
  final bool isStarting;
  final VoidCallback onTap;
  const _StartChatBar(
      {required this.session,
      required this.isStarting,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cardBg,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: ElevatedButton.icon(
        onPressed: isStarting ? null : onTap,
        icon: isStarting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.chat_bubble_rounded),
        label: Text(
          isStarting
              ? 'Starting...'
              // Offline + urgent available → urgent rate; else normal rate
              : 'Start Chat · ${(!session.astrologerOnline && session.hasUrgentChat) ? session.urgentChatRateLabel : session.chatRateLabel}',
          style: const TextStyle(fontSize: 15),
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
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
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
                ? _FileBubble(url: message.fileUrl!, isAstro: isAstro)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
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
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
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
    );
  }
}

class _ImageBubble extends StatelessWidget {
  final String url;
  final bool isAstro;
  const _ImageBubble({required this.url, required this.isAstro});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: 220,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Padding(
          padding: EdgeInsets.all(12),
          child: Icon(Icons.broken_image_rounded,
              color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _FileBubble extends StatelessWidget {
  final String url;
  final bool isAstro;
  const _FileBubble({required this.url, required this.isAstro});

  @override
  Widget build(BuildContext context) {
    final name = url.split('/').last;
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
                name,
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
                Text(
                  'Wallet Balance: ₹${session.walletBalance.toStringAsFixed(2)}',
                  style: AppTextStyles.bodyMedium
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (!session.canStart) ...[
            const SizedBox(height: 8),
            Text(
              'Insufficient balance. Minimum ₹${session.minBalanceToStart.toStringAsFixed(0)} required.',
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
              Text(
                'Wallet: ₹${session.walletBalance.toStringAsFixed(2)}',
                style: AppTextStyles.bodyMedium
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ]),
          ),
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
