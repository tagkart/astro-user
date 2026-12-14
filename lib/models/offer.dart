/// Recharge offer — set by admin, shown on user wallet.
/// e.g. "Recharge ₹1000, get 10% extra" or "Flat ₹50 cashback on ₹500"
class RechargeOffer {
  final int id;
  final String title;
  final String? description;
  final double minAmount;      // recharge at least this much
  final double bonusPercent;  // e.g. 10 = 10% extra balance
  final double bonusFlat;      // e.g. 50 = flat ₹50 extra
  final String? couponCode;   // if offer needs a coupon code
  final bool isActive;
  final int bonusMinutes;     // chat / call minutes on top

  const RechargeOffer({
    required this.id,
    required this.title,
    this.description,
    required this.minAmount,
    this.bonusPercent = 0,
    this.bonusFlat = 0,
    this.couponCode,
    this.isActive = true,
    this.bonusMinutes = 0,
  });

  factory RechargeOffer.fromJson(Map<String, dynamic> json) => RechargeOffer(
        id: json['id'] as int,
        title: json['title'] as String,
        description: json['description'] as String?,
        minAmount: (json['min_amount'] as num?)?.toDouble() ?? 0,
        bonusPercent: (json['bonus_percent'] as num?)?.toDouble() ?? 0,
        bonusFlat: (json['bonus_flat'] as num?)?.toDouble() ?? 0,
        couponCode: json['coupon_code'] as String?,
        isActive: (json['is_active'] as int?) == 1,
        bonusMinutes: (json['bonus_minutes'] as num?)?.toInt() ?? 0,
      );

  /// Short badge text: extra money and / or minutes
  String get badgeText {
    final parts = <String>[];
    if (bonusPercent > 0) {
      parts.add('+${bonusPercent.toStringAsFixed(0)}% extra');
    } else if (bonusFlat > 0) {
      parts.add('+\u20B9${bonusFlat.toInt()} extra');
    }
    if (bonusMinutes > 0) parts.add('+$bonusMinutes min');
    return parts.join('  ');
  }

  /// How much extra the user gets for a given recharge amount
  double bonusFor(double amount) {
    if (amount < minAmount) return 0;
    var bonus = bonusFlat;
    if (bonusPercent > 0) bonus += amount * bonusPercent / 100;
    return bonus;
  }

  bool appliesTo(double amount) => amount >= minAmount && isActive;
}

/// Coupon — user enters code at recharge, gets discount/cashback
class Coupon {
  final int id;
  final String code;
  final String title;
  final double minRecharge;
  final double discountPercent; // % off on recharge amount
  final double discountFlat;   // flat ₹ off
  final double maxDiscount;    // cap for % discounts
  final DateTime? validTill;
  final bool isActive;
  final int bonusMinutes; // coupon of type 'Minutes'

  // From the server (same numbers as the website recharge page)
  final String validity;     // "Valid 13 Dec 2026 to 19 Dec 2026"
  final String benefit;      // "₹300 extra wallet credit"
  final String summary;      // "You pay ₹4,000 and get ₹4,300 ... Coupon X: Valid ..."
  final double exAmount;     // worked example: recharge amount
  final double exPay;        // ... what the user pays
  final double exCredit;     // ... what lands in the wallet
  final double exExtra;      // ... extra value
  final int exMinutes;       // ... minutes (chat / call)

  bool get hasExample => exAmount > 0;

  const Coupon({
    required this.id,
    required this.code,
    required this.title,
    required this.minRecharge,
    this.discountPercent = 0,
    this.discountFlat = 0,
    this.maxDiscount = 0,
    this.validTill,
    this.isActive = true,
    this.bonusMinutes = 0,
    this.validity = '',
    this.benefit = '',
    this.summary = '',
    this.exAmount = 0,
    this.exPay = 0,
    this.exCredit = 0,
    this.exExtra = 0,
    this.exMinutes = 0,
  });

  factory Coupon.fromJson(Map<String, dynamic> json) => Coupon(
        validity: json['validity']?.toString() ?? '',
        benefit: json['benefit']?.toString() ?? '',
        summary: json['summary']?.toString() ?? '',
        exAmount: _num(json['example'], 'amount'),
        exPay: _num(json['example'], 'pay'),
        exCredit: _num(json['example'], 'credit'),
        exExtra: _num(json['example'], 'extra'),
        exMinutes: _num(json['example'], 'minutes').round(),
        id: json['id'] as int,
        code: json['code'] as String,
        title: json['title'] as String? ?? '',
        minRecharge: (json['min_recharge'] as num?)?.toDouble() ?? 0,
        discountPercent:
            (json['discount_percent'] as num?)?.toDouble() ?? 0,
        discountFlat: (json['discount_flat'] as num?)?.toDouble() ?? 0,
        maxDiscount: (json['max_discount'] as num?)?.toDouble() ?? 0,
        validTill: json['valid_till'] != null
            ? DateTime.tryParse(json['valid_till'] as String)
            : null,
        isActive: (json['is_active'] as int?) == 1,
        bonusMinutes: (json['bonus_minutes'] as num?)?.toInt() ?? 0,
      );

  static double _num(dynamic map, String key) =>
      map is Map ? ((map[key] as num?)?.toDouble() ?? 0) : 0;

  bool get isValid {
    if (!isActive) return false;
    if (validTill != null && DateTime.now().isAfter(validTill!)) return false;
    return true;
  }

  /// Savings for a given recharge amount
  double savingsFor(double amount) {
    if (amount < minRecharge || !isValid) return 0;
    if (discountPercent > 0) {
      final saving = amount * discountPercent / 100;
      return maxDiscount > 0 ? (saving > maxDiscount ? maxDiscount : saving) : saving;
    }
    return discountFlat;
  }

  /// Total balance the user will get (amount + offer bonus - nothing)
  double totalFor(double amount, RechargeOffer? offer) {
    final bonus = offer?.bonusFor(amount) ?? 0;
    return amount + bonus;
  }
}
