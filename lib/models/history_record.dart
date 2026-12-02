/// A consultation record — audio call or chat session.
/// Shows duration (time) and amount deducted (price),
/// like the website's user section.
class HistoryRecord {
  final int id;
  final String type;        // 'audio' | 'chat'
  final int billedMinutes;  // total billed minutes
  final int billedSeconds;  // extra seconds beyond minutes
  final double ratePerMinute;
  final double totalCharged;
  final String status;      // 'completed' | 'missed' | 'declined'
  final DateTime startedAt;
  final DateTime? endedAt;

  const HistoryRecord({
    required this.id,
    required this.type,
    required this.billedMinutes,
    this.billedSeconds = 0,
    required this.ratePerMinute,
    required this.totalCharged,
    required this.status,
    required this.startedAt,
    this.endedAt,
  });

  factory HistoryRecord.fromJson(Map<String, dynamic> j) => HistoryRecord(
        id: int.parse(j['id'].toString()),
        type: j['type'] as String? ?? 'chat',
        billedMinutes: int.tryParse(j['billed_minutes'].toString()) ?? 0,
        billedSeconds: int.tryParse(j['billed_seconds'].toString()) ?? 0,
        ratePerMinute:
            double.tryParse(j['rate_per_minute'].toString()) ?? 0,
        totalCharged:
            double.tryParse(j['total_charged'].toString()) ?? 0,
        status: j['status'] as String? ?? 'completed',
        startedAt: DateTime.tryParse(j['started_at']?.toString() ?? '') ??
            DateTime.now(),
        endedAt: j['ended_at'] != null
            ? DateTime.tryParse(j['ended_at'].toString())
            : null,
      );

  bool get isCall => type == 'audio';
  bool get isChat => type == 'chat';
  bool get isMissed => status == 'missed' || status == 'declined';

  /// Human readable duration: "12 min", "1 hr 5 min", "45 sec"
  String get durationLabel {
    if (isMissed) return '—';
    if (billedMinutes == 0) return '$billedSeconds sec';
    if (billedMinutes < 60) return '$billedMinutes min';
    final h = billedMinutes ~/ 60;
    final m = billedMinutes % 60;
    return m > 0 ? '$h hr $m min' : '$h hr';
  }

  /// Human readable charge: "₹120.00" or "Free" for missed
  String get chargeLabel =>
      isMissed || totalCharged <= 0 ? '—' : '₹${totalCharged.toStringAsFixed(2)}';

  String get statusLabel {
    switch (status) {
      case 'completed':
        return 'Completed';
      case 'missed':
        return 'Missed';
      case 'declined':
        return 'Declined';
      default:
        return status;
    }
  }
}
