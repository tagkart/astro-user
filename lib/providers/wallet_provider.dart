import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/wallet_api.dart';
import '../models/offer.dart';

class WalletState {
  final double balance;
  final double minRecharge;   // admin-set min limit (e.g. ₹500)
  final double totalSavings;  // lifetime savings via offers/coupons
  final List<RechargeOffer> offers;
  final List<Coupon> coupons;
  final List<Transaction> transactions;
  final List<Transaction> minuteTransactions; // Minutes history
  final int freeSeconds;      // Minutes wallet balance (seconds)
  final String freeLabel;     // e.g. '5 min'
  final bool isLoading;
  final bool isRecharging;
  final String? error;
  final String? successMessage;

  const WalletState({
    this.balance = 0,
    this.minRecharge = 100,
    this.totalSavings = 0,
    this.offers = const [],
    this.coupons = const [],
    this.transactions = const [],
    this.minuteTransactions = const [],
    this.freeSeconds = 0,
    this.freeLabel = '0 min',
    this.isLoading = false,
    this.isRecharging = false,
    this.error,
    this.successMessage,
  });

  WalletState copyWith({
    double? balance,
    double? minRecharge,
    double? totalSavings,
    List<RechargeOffer>? offers,
    List<Coupon>? coupons,
    List<Transaction>? transactions,
    List<Transaction>? minuteTransactions,
    int? freeSeconds,
    String? freeLabel,
    bool? isLoading,
    bool? isRecharging,
    String? error,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) =>
      WalletState(
        balance: balance ?? this.balance,
        minRecharge: minRecharge ?? this.minRecharge,
        totalSavings: totalSavings ?? this.totalSavings,
        offers: offers ?? this.offers,
        coupons: coupons ?? this.coupons,
        transactions: transactions ?? this.transactions,
        minuteTransactions: minuteTransactions ?? this.minuteTransactions,
        freeSeconds: freeSeconds ?? this.freeSeconds,
        freeLabel: freeLabel ?? this.freeLabel,
        isLoading: isLoading ?? this.isLoading,
        isRecharging: isRecharging ?? this.isRecharging,
        error: clearError ? null : (error ?? this.error),
        successMessage:
            clearSuccess ? null : (successMessage ?? this.successMessage),
      );
}

class WalletNotifier extends StateNotifier<WalletState> {
  WalletNotifier() : super(const WalletState());

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        WalletApi.instance.fetchSummary(),
        WalletApi.instance.fetchOffers(),
        WalletApi.instance.fetchCoupons(),
        WalletApi.instance.fetchTransactions(),
        WalletApi.instance
            .fetchMinuteTransactions()
            .catchError((_) => <Transaction>[]),
      ]);
      final summary = results[0] as Map<String, dynamic>;
      state = state.copyWith(
        balance: (summary['balance'] as num?)?.toDouble() ?? 0,
        minRecharge: (summary['min_recharge'] as num?)?.toDouble() ?? 100,
        totalSavings:
            (summary['total_savings'] as num?)?.toDouble() ?? 0,
        offers: results[1] as List<RechargeOffer>,
        coupons: results[2] as List<Coupon>,
        transactions: results[3] as List<Transaction>,
        minuteTransactions: results[4] as List<Transaction>,
        freeSeconds: (summary['free_seconds'] as num?)?.toInt() ?? 0,
        freeLabel: summary['free_label']?.toString() ?? '0 min',
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Apply coupon code for an amount — returns error or null
  /// [onData] receives the server numbers (pay, credit, extra, minutes, dates).
  Future<String?> applyCoupon(String code, double amount,
      {void Function(Map<String, dynamic> data)? onData}) async {
    final data =
        await WalletApi.instance.validateCoupon(code, amount);
    if (data == null) return 'Coupon not found or expired.';
    if (data['valid'] != true) {
      return (data['message'] as String?) ?? 'Coupon not valid.';
    }
    onData?.call(data);
    return null;
  }

  /// Create a recharge — returns payment URL or null
  Future<String?> recharge(
    double amount, {
    String? couponCode,
    int? offerId,
  }) async {
    state = state.copyWith(isRecharging: true, clearError: true);
    try {
      final data = await WalletApi.instance.createRecharge(
        amount,
        couponCode: couponCode,
        offerId: offerId,
      );
      state = state.copyWith(isRecharging: false);
      // Wallet is refreshed after the payment screen closes
      final url = data['payment_url']?.toString() ?? '';
      if (url.isEmpty) {
        state = state.copyWith(
            error: 'Could not start the payment. Please try again.');
        return null;
      }
      return url;
    } catch (e) {
      state = state.copyWith(isRecharging: false, error: e.toString());
      return null;
    }
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

final walletProvider = StateNotifierProvider<WalletNotifier, WalletState>(
  (_) => WalletNotifier(),
);
