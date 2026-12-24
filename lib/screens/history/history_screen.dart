import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/history_record.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_action_provider.dart';
import '../../providers/history_provider.dart';
import '../../widgets/recording_player.dart';

// Same colours as the Chat screen buttons: Chat orange, Call green
const _chatColor = Color(0xFFF57C00);
const _callColor = AppColors.success;

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ref.read(isAuthenticatedProvider)) {
        // Re-opening the screen refreshes quietly; the spinner is for the first load
        final have = ref.read(historyProvider).records.isNotEmpty;
        ref.read(historyProvider.notifier).fetch(silent: have);
      }
    });
  }

  /// "Call again" / "Chat again": open Chat and its start sheet right away.
  void _again(HistoryRecord r) {
    ref.read(chatQuickActionProvider.notifier).state =
        r.isCall ? 'call' : 'chat';
    context.go('/chat');
  }

  /// Clear ONLY the call history ('audio') or ONLY the chat history ('chat').
  Future<void> _confirmClear(String kind) async {
    final isCall = kind == 'audio';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isCall ? 'Clear call history?' : 'Clear chat history?'),
        content: Text(isCall
            ? 'Your call history and its call recordings will be removed from your side only. Chat history stays.'
            : 'Your chat history will be removed from your side only. Call history and recordings stay.'),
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
    if (ok != true || !mounted) return;
    final done = await ref.read(historyProvider.notifier).clearType(kind);
    if (done && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(isCall ? 'Call history cleared' : 'Chat history cleared'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    if (!isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('History')),
        body: _LoginRequiredView(onLogin: () => context.go('/login')),
      );
    }

    final state = ref.watch(historyProvider);

    // Error snackbar
    ref.listen<HistoryState>(historyProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        ref.read(historyProvider.notifier).clearError();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          // Two separate options: call history and chat history
          PopupMenuButton<String>(
            tooltip: 'Clear history',
            icon: const Icon(Icons.delete_sweep_outlined),
            onSelected: _confirmClear,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'audio',
                child: Row(children: [
                  Icon(Icons.phone_in_talk_rounded, size: 18, color: _callColor),
                  SizedBox(width: 10),
                  Text('Clear call history'),
                ]),
              ),
              PopupMenuItem(
                value: 'chat',
                child: Row(children: [
                  Icon(Icons.chat_bubble_rounded, size: 18, color: _chatColor),
                  SizedBox(width: 10),
                  Text('Clear chat history'),
                ]),
              ),
            ],
          ),
        ],
        // One slim line: All · Call · Chat (icons only for call and chat)
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: _FilterPill(
                    label: 'All',
                    selected: state.filter == 'all',
                    onTap: () =>
                        ref.read(historyProvider.notifier).setFilter('all'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterPill(
                    icon: Icons.phone_in_talk_rounded,
                    semantics: 'Calls',
                    selected: state.filter == 'audio',
                    onTap: () =>
                        ref.read(historyProvider.notifier).setFilter('audio'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterPill(
                    icon: Icons.chat_bubble_rounded,
                    semantics: 'Chats',
                    selected: state.filter == 'chat',
                    onTap: () =>
                        ref.read(historyProvider.notifier).setFilter('chat'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: state.isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : state.records.isEmpty
              ? RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () =>
                      ref.read(historyProvider.notifier).fetch(silent: true),
                  child: ListView(
                    children: const [
                      SizedBox(height: 120),
                      Icon(Icons.history_rounded,
                          size: 56, color: AppColors.textSecondary),
                      SizedBox(height: 14),
                      Center(
                        child: Text('No Records Yet',
                            style: AppTextStyles.titleMedium),
                      ),
                      SizedBox(height: 6),
                      Center(
                        child: Text(
                          'Your calls and chat consultations will appear here.',
                          style: AppTextStyles.bodySmall,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () =>
                      ref.read(historyProvider.notifier).fetch(silent: true),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    // +1: the totals line on top
                    itemCount: state.records.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      if (i == 0) return _TotalsLine(state: state);
                      final r = state.records[i - 1];
                      return _HistoryCard(
                        record: r,
                        onAgain: () => _again(r),
                      );
                    },
                  ),
                ),
    );
  }
}

// ── Totals line (one small line, scrolls with the list) ──────────────────────
class _TotalsLine extends StatelessWidget {
  final HistoryState state;
  const _TotalsLine({required this.state});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.schedule_rounded,
            size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(HistoryRecord.fmtSeconds(state.totalSeconds),
            style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
        const SizedBox(width: 12),
        const Icon(Icons.currency_rupee_rounded,
            size: 14, color: AppColors.textSecondary),
        Text('${state.totalSpent.toStringAsFixed(0)} spent',
            style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
      ],
    );
  }
}

// ── History card ─────────────────────────────────────────────────────────────
class _HistoryCard extends StatelessWidget {
  final HistoryRecord record;
  final VoidCallback onAgain;
  const _HistoryCard({required this.record, required this.onAgain});

  @override
  Widget build(BuildContext context) {
    final r = record;
    final missed = r.isMissed;
    final accent = r.isCall ? _callColor : _chatColor;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top: type, date, status ────────────────────────────────────
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withOpacity(0.12),
                ),
                child: Icon(
                  r.isCall
                      ? Icons.phone_in_talk_rounded
                      : Icons.chat_bubble_rounded,
                  size: 19,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.isCall ? 'Call' : 'Chat',
                        style: AppTextStyles.titleSmall),
                    const SizedBox(height: 1),
                    Text('${_fmtDate(r.startedAt)} · ${_fmtTime(r.startedAt)}',
                        style: AppTextStyles.caption),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: missed
                      ? AppColors.danger.withOpacity(0.08)
                      : AppColors.success.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  r.statusLabel,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: missed ? AppColors.danger : AppColors.success,
                  ),
                ),
              ),
            ],
          ),

          // ── Total time + amount ────────────────────────────────────────
          if (!missed) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total duration', style: AppTextStyles.caption),
                      const SizedBox(height: 1),
                      Text(r.durationLabel,
                          style: AppTextStyles.titleMedium
                              .copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Deducted', style: AppTextStyles.caption),
                    const SizedBox(height: 1),
                    Text(
                      r.totalCharged > 0
                          ? '₹${r.totalCharged.toStringAsFixed(2)}'
                          : '₹0',
                      style: AppTextStyles.titleMedium.copyWith(
                        fontWeight: FontWeight.w700,
                        color: r.totalCharged > 0
                            ? AppColors.danger
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // ── How the time was paid ────────────────────────────────────
            if (r.hasBreakdown &&
                (r.freeSeconds > 0 ||
                    r.minutesSeconds > 0 ||
                    r.paidSeconds > 0)) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    if (r.freeSeconds > 0)
                      _PartRow(
                        color: AppColors.info,
                        label: 'Free time',
                        value: HistoryRecord.fmtSeconds(r.freeSeconds),
                      ),
                    if (r.minutesSeconds > 0)
                      _PartRow(
                        color: AppColors.success,
                        label: 'From Minutes',
                        value: HistoryRecord.fmtSeconds(r.minutesSeconds),
                      ),
                    if (r.paidSeconds > 0)
                      _PartRow(
                        color: AppColors.danger,
                        label: 'From wallet',
                        value:
                            '${HistoryRecord.fmtSeconds(r.paidSeconds)} · ₹${r.totalCharged.toStringAsFixed(2)}',
                      ),
                  ],
                ),
              ),
            ],
          ],

          // Call recording: right above "Call again"
          if (r.hasRecording) ...[
            const SizedBox(height: 12),
            RecordingPlayer(
              url: r.recordingUrl!,
              durationSec: r.recordingDuration,
              expiresInDays: r.recordingExpiresIn,
              timeLabel: r.recordingTime,
            ),
          ],
          // ── Bottom: rate + again ───────────────────────────────────────
          const SizedBox(height: 12),
          Row(
            children: [
              Text('₹${r.ratePerMinute.toStringAsFixed(0)}/min',
                  style: AppTextStyles.caption
                      .copyWith(fontWeight: FontWeight.w600)),
              const Spacer(),
              GestureDetector(
                onTap: onAgain,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                          r.isCall
                              ? Icons.phone_rounded
                              : Icons.chat_bubble_rounded,
                          size: 14,
                          color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        r.isCall ? 'Call again' : 'Chat again',
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12,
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
        ],
      ),
    );
  }

  static String _fmtDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  static String _fmtTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// ── One line of "how it was paid" ────────────────────────────────────────────
class _PartRow extends StatelessWidget {
  final Color color;
  final String label;
  final String value;
  const _PartRow(
      {required this.color, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: AppTextStyles.bodySmall)),
          Text(value,
              style: AppTextStyles.bodySmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}

// ── Filter pill: "All" as text, call / chat as icons only ────────────────────
class _FilterPill extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final String? semantics;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    this.label,
    this.icon,
    this.semantics,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.primary : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      label: semantics ?? label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? Colors.white : Colors.white.withOpacity(0.3),
            ),
          ),
          child: icon != null
              ? Icon(icon, size: 19, color: fg)
              : Text(
                  label ?? '',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
        ),
      ),
    );
  }
}

// ── Login required ───────────────────────────────────────────────────────────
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
              'Please login to view your call and chat history.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium
                  .copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 180,
              child: ElevatedButton(
                onPressed: onLogin,
                child: const Text('Login'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
