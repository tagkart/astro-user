import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../providers/wallet_provider.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() =>
      _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  bool _showMinutes = false; // false = money wallet, true = Free Minutes

  @override
  void initState() {
    super.initState();
    // Refresh wallet data to get all transactions
    Future.microtask(
        () => ref.read(walletProvider.notifier).fetch());
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(walletProvider);
    final list =
        _showMinutes ? wallet.minuteTransactions : wallet.transactions;

    return Scaffold(
      appBar: AppBar(
        title: const Text('All Transactions'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          // Wallet (money) | Free Minutes
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Wallet'),
                  selected: !_showMinutes,
                  onSelected: (_) => setState(() => _showMinutes = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(wallet.freeSeconds > 0
                      ? 'Free Minutes (${wallet.freeLabel})'
                      : 'Free Minutes'),
                  selected: _showMinutes,
                  onSelected: (_) => setState(() => _showMinutes = true),
                ),
              ],
            ),
          ),
          Expanded(
            child: wallet.isLoading && list.isEmpty
                ? const Center(
                    child:
                        CircularProgressIndicator(color: AppColors.primary))
                : list.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.receipt_long_rounded,
                                size: 56, color: AppColors.textSecondary),
                            const SizedBox(height: 14),
                            Text(
                                _showMinutes
                                    ? 'No Free Minutes Yet'
                                    : 'No Transactions Yet',
                                style: AppTextStyles.titleMedium),
                            const SizedBox(height: 6),
                            Text(
                              _showMinutes
                                  ? 'Free minutes from offers, coupons and\nadmin will appear here.'
                                  : 'Your wallet recharges and\nconsultation deductions will appear here.',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodySmall,
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        color: AppColors.primary,
                        onRefresh: () =>
                            ref.read(walletProvider.notifier).fetch(),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: list.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) =>
                              _TransactionTile(t: list[i]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

// ── Single transaction tile ─────────────────────────────────────────────────

class _TransactionTile extends StatelessWidget {
  final dynamic t; // Transaction from wallet_api.dart

  const _TransactionTile({required this.t});

  @override
  Widget build(BuildContext context) {
    final isCredit = t.type == 'credit';
    final bool isMinutes = t.isMinutes == true;
    final String amountText = isMinutes
        ? '${isCredit ? '+' : '-'}${t.label}'
        : '${isCredit ? '+' : '-'}\u20B9${t.amount.toStringAsFixed(0)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          // Icon
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isCredit
                  ? AppColors.success.withOpacity(0.1)
                  : AppColors.danger.withOpacity(0.1),
            ),
            child: Icon(
              isMinutes
                  ? Icons.hourglass_bottom_rounded
                  : (isCredit
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded),
              size: 18,
              color: isCredit ? AppColors.success : AppColors.danger,
            ),
          ),
          const SizedBox(width: 12),

          // Description + date
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.description,
                  style: AppTextStyles.bodyMedium
                      .copyWith(fontWeight: FontWeight.w500),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _fmtDate(t.createdAt),
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // Amount
          Text(
            amountText,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isCredit ? AppColors.success : AppColors.danger,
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
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year}  $h:$m';
  }
}
