import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/minutes_format.dart';
import '../../core/app_text_styles.dart';
import '../../models/offer.dart';
import '../../providers/wallet_provider.dart';
import '../payment/payment_webview_screen.dart';

/// Full wallet recharge screen — website-like experience:
/// balance, offers, amount input with min limit, coupon apply,
/// clear savings breakdown, payment URL open.
class RechargeScreen extends ConsumerStatefulWidget {
  /// Set when opened from a coupon card on Home: the coupon is applied
  /// automatically for [initialAmount] (or the coupon's own minimum).
  final String? initialCoupon;
  final double? initialAmount;
  const RechargeScreen({super.key, this.initialCoupon, this.initialAmount});

  @override
  ConsumerState<RechargeScreen> createState() => _RechargeScreenState();
}

class _RechargeScreenState extends ConsumerState<RechargeScreen> {
  final _amountCtrl = TextEditingController();
  final _couponCtrl = TextEditingController();

  double? _amount;
  RechargeOffer? _selectedOffer;
  Coupon? _appliedCoupon;
  String? _couponError;
  bool _checkingCoupon = false;
  // Exact numbers from the server for the applied coupon (pay, credit, extra,
  // minutes, dates) so the app and the website always show the same thing.
  Map<String, dynamic>? _couponData;
  Timer? _reapplyTimer;

  // Preset amounts — built from offers + min limit
  List<double> get _presets {
    final min = ref.read(walletProvider).minRecharge;
    final amounts = <double>[min, min * 2, min * 4, min * 10];
    // Also add offer min amounts
    for (final o in ref.read(walletProvider).offers) {
      if (!amounts.contains(o.minAmount) && o.minAmount >= min) {
        amounts.add(o.minAmount);
      }
    }
    amounts.sort();
    return amounts;
  }

  bool get _hasQuote => _appliedCoupon != null && _couponData != null;

  double _q(String key, double fallback) =>
      (_couponData?[key] as num?)?.toDouble() ?? fallback;

  double get _bonus => _couponData?['offer_dropped'] == true
      ? 0
      : (_selectedOffer?.bonusFor(_amount ?? 0) ?? 0);

  double get _couponSavings =>
      _appliedCoupon?.savingsFor(_amount ?? 0) ?? 0;

  double get _totalSavings => _hasQuote
      ? _q('extra', 0)
      : (_bonus > 0 ? _bonus : _couponSavings);

  /// Minutes this recharge adds (offer + coupon)
  int get _freeMinutes => _hasQuote
      ? _q('minutes_total', 0).round()
      : (_selectedOffer?.bonusMinutes ?? 0) +
          (_appliedCoupon?.bonusMinutes ?? 0);

  /// What lands in the wallet
  double get _walletCredit => _hasQuote
      ? _q('credit', (_amount ?? 0))
      : (_amount ?? 0) + _bonus + _couponSavings;

  /// What the user actually pays (a discount coupon lowers it)
  double get _payAmount =>
      _hasQuote ? _q('pay', (_amount ?? 0)) : (_amount ?? 0);

  @override
  void initState() {
    super.initState();
    final code = widget.initialCoupon?.trim().toUpperCase();
    if (code != null && code.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoApply(code));
    }
  }

  /// Coupon card tapped on Home: fill the amount and apply the coupon.
  Future<void> _autoApply(String code) async {
    await ref.read(walletProvider.notifier).fetch();
    if (!mounted) return;
    final wallet = ref.read(walletProvider);
    final match = wallet.coupons.where((c) => c.code.toUpperCase() == code);
    var amt = widget.initialAmount ??
        (match.isNotEmpty && match.first.minRecharge > 0
            ? match.first.minRecharge
            : wallet.minRecharge);
    if (amt < wallet.minRecharge) amt = wallet.minRecharge;
    setState(() {
      _amount = amt;
      _amountCtrl.text = amt.toInt().toString();
      _couponCtrl.text = code;
      _autoPickOffer();
    });
    await _applyCoupon();
  }

  /// Amount changed while a coupon is applied: ask the server again.
  void _scheduleReapply() {
    if (_appliedCoupon == null) return;
    _reapplyTimer?.cancel();
    _reapplyTimer = Timer(const Duration(milliseconds: 450), () {
      if (mounted && _amount != null) _applyCoupon();
    });
  }

  @override
  void dispose() {
    _reapplyTimer?.cancel();
    _amountCtrl.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  void _selectPreset(double v) {
    setState(() {
      _amount = v;
      _amountCtrl.text = v.toInt().toString();
      _autoPickOffer();
    });
    _scheduleReapply();
  }

  /// Auto-apply the best offer for this amount
  void _autoPickOffer() {
    final offers = ref.read(walletProvider).offers;
    RechargeOffer? best;
    for (final o in offers) {
      if (o.appliesTo(_amount ?? 0)) {
        // Same rule as the server: the biggest amount pack that fits
        if (best == null || o.minAmount > best.minAmount) {
          best = o;
        }
      }
    }
    _selectedOffer = best;
  }

  Future<void> _applyCoupon() async {
    final code = _couponCtrl.text.trim().toUpperCase();
    if (code.isEmpty || _amount == null) {
      setState(() => _couponError = 'Enter amount first, then coupon code.');
      return;
    }
    setState(() {
      _checkingCoupon = true;
      _couponError = null;
    });
    Map<String, dynamic>? quote;
    final err = await ref
        .read(walletProvider.notifier)
        .applyCoupon(code, _amount!, onData: (d) => quote = d);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _couponError = err;
        _appliedCoupon = null;
        _couponData = null;
        _checkingCoupon = false;
      });
      return;
    }
    // Find local match for savings display
    final match = ref
        .read(walletProvider)
        .coupons
        .where((c) =>
            c.code.toUpperCase() == code && c.isValid)
        .toList();
    setState(() {
      // A valid code that is not in the public list (e.g. a private coupon)
      // is still applied, using the server numbers.
      _appliedCoupon = match.isNotEmpty
          ? match.first
          : Coupon(
              id: 0,
              code: code,
              title: (quote?['message'] as String?) ?? code,
              minRecharge: 0,
              bonusMinutes: (quote?['bonus_minutes'] as num?)?.toInt() ?? 0,
              validity: (quote?['validity'] as String?) ?? '',
            );
      _couponData = quote;
      _checkingCoupon = false;
    });
  }

  Future<void> _pay() async {
    final amount = _amount;
    final state = ref.read(walletProvider);
    if (amount == null || amount < state.minRecharge) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Minimum recharge is ₹${state.minRecharge.toInt()}.'),
        backgroundColor: AppColors.danger,
      ));
      return;
    }
    final notifier = ref.read(walletProvider.notifier);
    final before = state.balance;
    final url = await notifier.recharge(
      amount,
      couponCode: _appliedCoupon?.code,
      offerId: _selectedOffer?.id,
    );
    // Error already shown by the walletProvider listener
    if (url == null || !mounted) return;

    // Razorpay inside the app (no external browser)
    final result = await PaymentWebViewScreen.open(
      context,
      url: url,
      title: 'Recharge ₹${amount.toStringAsFixed(0)}',
    );
    if (!mounted) return;

    // New balance + transactions
    await notifier.fetch();
    if (!mounted) return;
    final after = ref.read(walletProvider).balance;
    final credited = after > before;

    final String text;
    final Color color;
    if (result?.success == true || credited) {
      text = 'Recharge successful! New balance ₹${after.toStringAsFixed(2)}';
      color = AppColors.success;
    } else if (result?.success == false) {
      text = result!.title.isNotEmpty
          ? '${result.title}. ${result.message}'.trim()
          : 'Payment was not completed.';
      color = AppColors.danger;
    } else {
      text = 'Payment not completed. If money was deducted, it will be added shortly.';
      color = AppColors.primary;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: color,
    ));
    if (result?.success == true || credited) {
      setState(() {
        _amount = null;
        _amountCtrl.clear();
        _appliedCoupon = null;
        _couponData = null;
        _couponCtrl.clear();
        _selectedOffer = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletProvider);

    // Error snackbar
    ref.listen<WalletState>(walletProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        ref.read(walletProvider.notifier).clearError();
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Recharge Wallet')),
      body: state.isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Balance + savings summary ────────────────────────
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: AppColors.primaryGradient,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.account_balance_wallet,
                                color: Colors.white70, size: 16),
                            const SizedBox(width: 6),
                            Text('Current Balance',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 11,
                                  color:
                                      Colors.white.withOpacity(0.85),
                                )),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '₹ ${state.balance.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.hourglass_bottom_rounded,
                                  size: 13, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                'Minutes: ${minutesText(state.freeSeconds)} (used first)',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 10.5,
                                  color: Colors.white.withOpacity(0.95),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (state.totalSavings > 0) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.savings_outlined,
                                    size: 13, color: Colors.white),
                                const SizedBox(width: 5),
                                Text(
                                  'You saved ₹${state.totalSavings.toInt()} with offers so far',
                                  style: const TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 10.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── Offers section (admin-managed) ──────────────────────
                  if (state.offers.isNotEmpty) ...[
                    Row(
                      children: [
                        const Icon(Icons.local_offer,
                            color: AppColors.primary, size: 18),
                        const SizedBox(width: 6),
                        Text('Recharge Offers',
                            style: AppTextStyles.titleMedium),
                        const Spacer(),
                        Text('${state.offers.length} active',
                            style: AppTextStyles.bodySmall),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 120,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: 10),
                        itemCount: state.offers.length,
                        itemBuilder: (_, i) {
                          final offer = state.offers[i];
                          final selected =
                              _selectedOffer?.id == offer.id &&
                                  offer.appliesTo(_amount ?? 0);
                          return GestureDetector(
                            onTap: () => _selectPreset(
                                offer.minAmount.clamp(
                                    state.minRecharge, double.infinity)),
                            child: Container(
                              width: 220,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.cardBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.primary
                                      : offer.appliesTo(_amount ?? 0)
                                          ? AppColors.success
                                              .withOpacity(0.5)
                                          : AppColors.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Text('🎁',
                                          style: TextStyle(
                                              fontSize: 16)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          offer.title,
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 12,
                                            fontWeight:
                                                FontWeight.w600,
                                            color: selected
                                                ? Colors.white
                                                : AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (offer.description != null &&
                                      offer.description!.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      offer.description!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Poppins',
                                        fontSize: 10,
                                        color: selected
                                            ? Colors.white70
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets
                                        .symmetric(
                                        horizontal: 8,
                                        vertical: 3),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? Colors.white
                                              .withOpacity(0.2)
                                          : AppColors.success
                                              .withOpacity(0.1),
                                      borderRadius:
                                          BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      offer.badgeText,
                                      style: TextStyle(
                                        fontFamily: 'Poppins',
                                        fontSize: 10,
                                        fontWeight:
                                            FontWeight.w600,
                                        color: selected
                                            ? Colors.white
                                            : AppColors.success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Amount presets ──────────────────────────────────────
                  Text('Select Amount',
                      style: AppTextStyles.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Minimum recharge ₹${state.minRecharge.toInt()}',
                    style: AppTextStyles.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _presets
                        .map((v) => _presetChip(v, state.minRecharge))
                        .toList(),
                  ),
                  const SizedBox(height: 14),

                  // ── Custom amount ──────────────────────────────────────
                  TextFormField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'^\d+\.?\d{0,2}')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Enter Custom Amount',
                      prefixIcon: const Icon(Icons.currency_rupee,
                          color: AppColors.primary),
                      prefixText: '₹ ',
                      helperText:
                          'Minimum ₹${state.minRecharge.toInt()}',
                    ),
                    onChanged: (v) {
                      final amt = double.tryParse(v);
                      setState(() {
                        _amount = amt;
                        _autoPickOffer();
                      });
                      _scheduleReapply();
                    },
                  ),
                  const SizedBox(height: 16),

                  // ── Coupon ─────────────────────────────────────────────
                  Text('Have a Coupon?', style: AppTextStyles.titleMedium),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _couponCtrl,
                          textCapitalization:
                              TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: 'Coupon Code',
                            prefixIcon: const Icon(Icons.confirmation_number,
                                color: AppColors.primary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _checkingCoupon ? null : _applyCoupon,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(90, 50),
                        ),
                        child: _checkingCoupon
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white),
                              )
                            : const Text('Apply',
                                style: TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),
                  if (_couponError != null) ...[
                    const SizedBox(height: 6),
                    Text(_couponError!,
                        style: AppTextStyles.bodySmall
                            .copyWith(color: AppColors.danger)),
                  ],
                  if (_appliedCoupon != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.check_circle,
                            size: 15, color: AppColors.success),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            _freeMinutes > 0 && _totalSavings <= 0
                                ? '${_appliedCoupon!.code} applied — $_freeMinutes minutes'
                                : '${_appliedCoupon!.code} applied — you get ₹${_totalSavings.toStringAsFixed(0)} extra',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() {
                            _appliedCoupon = null;
                            _couponData = null;
                            _couponCtrl.clear();
                          }),
                          child: const Icon(Icons.close,
                              size: 16, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ],
                  // Same sentence as the website: pay, get, extra, minutes, dates
                  if (_hasQuote &&
                      ((_couponData!['summary'] as String?) ?? '')
                          .isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: AppColors.success.withOpacity(0.25)),
                      ),
                      child: Text(
                        _couponData!['summary'] as String,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.success,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // ── Savings breakdown ────────────────────────────────────
                  if (_amount != null && _amount! >= state.minRecharge) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: _totalSavings > 0
                                ? AppColors.success.withOpacity(0.4)
                                : AppColors.border),
                      ),
                      child: Column(
                        children: [
                          _breakdownRow('Recharge Amount',
                              '₹${_amount!.toStringAsFixed(0)}'),
                          if (_selectedOffer != null && _bonus > 0)
                            _breakdownRow(
                              'Bonus (${_selectedOffer!.title})',
                              '+₹${_bonus.toStringAsFixed(0)}',
                              isSaving: true,
                            ),
                          if (_appliedCoupon != null && _couponSavings > 0)
                            _breakdownRow(
                              'Coupon (${_appliedCoupon!.code})',
                              '+₹${_couponSavings.toStringAsFixed(0)}',
                              isSaving: true,
                            ),
                          if (_freeMinutes > 0)
                            _breakdownRow(
                              'Minutes (chat / call)',
                              '+$_freeMinutes min',
                              isSaving: true,
                            ),
                          const Divider(height: 20),
                          if (_payAmount != (_amount ?? 0))
                            _breakdownRow(
                              'You Pay',
                              '₹${_payAmount.toStringAsFixed(0)}',
                              isBold: true,
                            ),
                          _breakdownRow(
                            'Wallet Credit',
                            '₹${_walletCredit.toStringAsFixed(0)}',
                            isBold: true,
                          ),
                          if (_totalSavings > 0) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding:
                                  const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.success
                                    .withOpacity(0.08),
                                borderRadius:
                                    BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                      Icons.savings_outlined,
                                      size: 16,
                                      color: AppColors.success),
                                  const SizedBox(width: 6),
                                  Text(
                                    'You save ₹${_totalSavings.toStringAsFixed(0)} on this recharge!',
                                    style: const TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 12,
                                      fontWeight:
                                          FontWeight.w700,
                                      color: AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Pay button ──────────────────────────────────────────
                  ElevatedButton.icon(
                    onPressed:
                        state.isRecharging || _amount == null ? null : _pay,
                    icon: state.isRecharging
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.payment_rounded),
                    label: Text(
                      _amount != null && _amount! >= state.minRecharge
                          ? 'Pay ₹${_payAmount.toStringAsFixed(0)} via Razorpay'
                          : 'Select Amount to Recharge',
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── Note ────────────────────────────────────────────────
                  Row(
                    children: [
                      const Icon(Icons.lock_rounded, size: 14, color: AppColors.textSecondary),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Secure payment via Razorpay (UPI · Card · Net Banking). Wallet balance credited instantly after payment.',
                          style: AppTextStyles.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _presetChip(double v, double min) {
    final selected = _amount == v;
    return GestureDetector(
      onTap: () => _selectPreset(v),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : v >= min
                    ? AppColors.border
                    : AppColors.danger.withOpacity(0.4),
          ),
        ),
        child: Text(
          '₹${v.toInt()}',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected
                ? Colors.white
                : v >= min
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _breakdownRow(String label, String value,
      {bool isBold = false, bool isSaving = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: isBold
                  ? AppTextStyles.bodyMedium
                      .copyWith(fontWeight: FontWeight.w700)
                  : AppTextStyles.bodyMedium
                      .copyWith(color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              fontWeight:
                  isBold ? FontWeight.w700 : FontWeight.w600,
              color: isSaving
                  ? AppColors.success
                  : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
