import '../models/offer.dart';
import 'api_client.dart';

class Transaction {
  final int id;
  final double amount;
  final String type; // credit | debit
  final String description;
  final DateTime createdAt;
  final bool isMinutes; // Free Minutes wallet row (amount = minutes)
  final String label;   // e.g. '5 min' for minutes rows
  final String title;

  const Transaction({
    this.isMinutes = false,
    this.label = '',
    this.title = '',
    required this.id,
    required this.amount,
    required this.type,
    required this.description,
    required this.createdAt,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) => Transaction(
        id: json['id'] as int,
        amount: (json['amount'] as num).toDouble(),
        type: json['type'] as String,
        description: json['description'] as String? ?? '',
        isMinutes: json['kind'] == 'minutes',
        label: json['label'] as String? ?? '',
        title: json['title'] as String? ?? '',
        createdAt:
            DateTime.parse(json['created_at'] as String),
      );
}

class WalletApi {
  WalletApi._();
  static final WalletApi instance = WalletApi._();

  /// Current wallet balance + min recharge limit + total savings
  Future<Map<String, dynamic>> fetchSummary() async {
    final res = await ApiClient.instance.get('/wallet_balance.php');
    return res.data as Map<String, dynamic>;
  }

  /// Current wallet balance
  Future<double> fetchBalance() async {
    final data = await fetchSummary();
    return (data['balance'] as num).toDouble();
  }

  /// Minimum recharge amount set by admin (e.g. ₹500)
  Future<double> fetchMinRecharge() async {
    final data = await fetchSummary();
    return (data['min_recharge'] as num?)?.toDouble() ?? 100;
  }

  /// Total amount saved via offers/coupons so far
  Future<double> fetchTotalSavings() async {
    final data = await fetchSummary();
    return (data['total_savings'] as num?)?.toDouble() ?? 0;
  }

  /// Active recharge offers (managed by admin)
  Future<List<RechargeOffer>> fetchOffers() async {
    final res = await ApiClient.instance.get('/offers.php');
    final list = _toList(res.data, 'offers');
    return list
        .map((e) => RechargeOffer.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Available coupons (managed by admin)
  Future<List<Coupon>> fetchCoupons() async {
    final res = await ApiClient.instance.get('/coupons.php');
    final list = _toList(res.data, 'coupons');
    return list
        .map((e) => Coupon.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Validate a coupon code for a given amount
  /// Returns error message from server or null on success.
  Future<Map<String, dynamic>?> validateCoupon(
      String code, double amount) async {
    try {
      final res = await ApiClient.instance.get('/validate_coupon.php',
          queryParameters: {'code': code, 'amount': amount});
      return res.data as Map<String, dynamic>;
    } catch (e) {
      return null;
    }
  }

  /// Transaction history
  Future<List<Transaction>> fetchTransactions() async {
    final res = await ApiClient.instance.get('/transactions.php');
    final list = _toList(res.data, 'transactions');
    return list
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Free Minutes wallet history
  Future<List<Transaction>> fetchMinuteTransactions() async {
    final res = await ApiClient.instance
        .get('/transactions.php', queryParameters: {'wallet': 'minutes'});
    final list = _toList(res.data, 'transactions');
    return list
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Helper: extract a List from plain-list OR wrapped-map response
  static List<dynamic> _toList(dynamic raw, String key) {
    if (raw is List) return raw;
    if (raw is Map<String, dynamic>) {
      final v = raw[key] ?? raw['data'] ?? raw['items'];
      if (v is List) return v;
    }
    return [];
  }

  /// Create a recharge order — returns payment URL / order details
  /// Includes coupon code and selected offer id if any.
  Future<Map<String, dynamic>> createRecharge(
    double amount, {
    String? couponCode,
    int? offerId,
  }) async {
    final res = await ApiClient.instance.post('/create_recharge.php', data: {
      'amount': amount,
      if (couponCode != null) 'coupon_code': couponCode,
      if (offerId != null) 'offer_id': offerId,
    });
    return res.data as Map<String, dynamic>;
  }
}
