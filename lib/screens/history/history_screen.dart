import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/history_record.dart';
import '../../providers/auth_provider.dart';
import '../../providers/history_provider.dart';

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
        ref.read(historyProvider.notifier).fetch();
      }
    });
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
          IconButton(
            tooltip: 'Clear history',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear history?'),
                  content: const Text(
                      'Your call and chat history will be removed from your side only.'),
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
                await ref.read(historyProvider.notifier).clearAll();
              }
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(104),
          child: Column(
            children: [
              // ── Filter tabs ──────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'All',
                      icon: Icons.list_rounded,
                      selected: state.filter == 'all',
                      onTap: () => ref
                          .read(historyProvider.notifier)
                          .setFilter('all'),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Calls',
                      icon: Icons.phone_in_talk_rounded,
                      selected: state.filter == 'audio',
                      onTap: () => ref
                          .read(historyProvider.notifier)
                          .setFilter('audio'),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Chats',
                      icon: Icons.chat_bubble_rounded,
                      selected: state.filter == 'chat',
                      onTap: () => ref
                          .read(historyProvider.notifier)
                          .setFilter('chat'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // ── Summary chips ────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _SummaryChip(
                      icon: Icons.schedule_rounded,
                      label:
                          '${state.totalMinutes} min total',
                    ),
                    const SizedBox(width: 8),
                    _SummaryChip(
                      icon: Icons.currency_rupee_rounded,
                      label:
                          '₹${state.totalSpent.toStringAsFixed(0)} spent',
                      highlight: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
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
                      ref.read(historyProvider.notifier).fetch(),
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
                      ref.read(historyProvider.notifier).fetch(),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: state.records.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) =>
                        _HistoryCard(record: state.records[i]),
                  ),
                ),
    );
  }
}

// ── History card ─────────────────────────────────────────────────────────────
class _HistoryCard extends StatelessWidget {
  final HistoryRecord record;
  const _HistoryCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final missed = record.isMissed;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: record.isCall
                      ? AppColors.success.withOpacity(0.1)
                      : AppColors.primaryLight,
                ),
                child: Icon(
                  record.isCall
                      ? Icons.phone_in_talk_rounded
                      : Icons.chat_bubble_rounded,
                  size: 20,
                  color: record.isCall
                      ? AppColors.success
                      : AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.isCall ? 'Audio Call' : 'Chat Consultation',
                      style: AppTextStyles.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.calendar_today_outlined,
                            size: 11, color: AppColors.textSecondary),
                        const SizedBox(width: 3),
                        Text(_fmtDate(record.startedAt),
                            style: AppTextStyles.caption),
                        const SizedBox(width: 8),
                        Icon(Icons.access_time_rounded,
                            size: 11, color: AppColors.textSecondary),
                        const SizedBox(width: 3),
                        Text(_fmtTime(record.startedAt),
                            style: AppTextStyles.caption),
                      ],
                    ),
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
                  record.statusLabel,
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
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.person_rounded,
                  size: 12, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Text('Astro Bhushan', style: AppTextStyles.caption),
              const Spacer(),
              Text(
                '₹${record.ratePerMinute.toStringAsFixed(0)}/min',
                style: AppTextStyles.caption
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.timer_outlined,
                              size: 13,
                              color: missed
                                  ? AppColors.textSecondary
                                  : AppColors.primary),
                          const SizedBox(width: 4),
                          Text('Duration', style: AppTextStyles.caption),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        record.durationLabel,
                        style: AppTextStyles.titleSmall.copyWith(
                          color: missed
                              ? AppColors.textSecondary
                              : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 32, color: AppColors.border),
                Expanded(
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.currency_rupee_rounded,
                              size: 13,
                              color: missed
                                  ? AppColors.textSecondary
                                  : AppColors.danger),
                          const SizedBox(width: 4),
                          Text('Deducted', style: AppTextStyles.caption),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        record.chargeLabel,
                        style: AppTextStyles.titleSmall.copyWith(
                          color: missed
                              ? AppColors.textSecondary
                              : AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  String _fmtTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// ── Filter chip ──────────────────────────────────────────────────────────────
class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? Colors.white
                : Colors.white.withOpacity(0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 14,
                color: selected
                    ? AppColors.primary
                    : Colors.white.withOpacity(0.9)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.primary : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Summary chip ─────────────────────────────────────────────────────────────
class _SummaryChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;

  const _SummaryChip({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.primaryLight
            : Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 13,
              color: highlight
                  ? AppColors.primary
                  : Colors.white.withOpacity(0.9)),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: highlight ? AppColors.primary : Colors.white,
            ),
          ),
        ],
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
