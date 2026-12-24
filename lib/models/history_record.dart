/// A consultation record — audio call or chat session.
/// Shows the total time, how it was paid (free time, Minutes, wallet money)
/// and the amount deducted, like the website's user section.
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

  /// How the time was paid, in seconds (-1 = old server, not available).
  final int durationSeconds; // total
  final int freeSeconds;     // free time (first minute / new-user offer)
  final int minutesSeconds;  // from the Minutes wallet
  final int paidSeconds;     // from wallet money, at the per-minute rate
  /// Call recording of this call (signed stream link, 30 days). Null = none.
  final String? recordingUrl;
  final int recordingDuration;   // seconds (0 = read from the file)
  final int recordingExpiresIn;  // days left
  final String recordingTime;    // "24 Dec, 02:41 AM â€“ 02:42 AM"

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
    this.durationSeconds = -1,
    this.freeSeconds = 0,
    this.minutesSeconds = 0,
    this.paidSeconds = 0,
    this.recordingUrl,
    this.recordingDuration = 0,
    this.recordingExpiresIn = 0,
    this.recordingTime = '',
  });

  static int _int(dynamic v, [int fallback = 0]) =>
      v == null ? fallback : (int.tryParse(v.toString()) ?? fallback);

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
        durationSeconds: _int(j['duration_seconds'], -1),
        freeSeconds: _int(j['free_seconds']),
        minutesSeconds: _int(j['minutes_seconds']),
        paidSeconds: _int(j['paid_seconds']),
        recordingUrl: (j['recording_url']?.toString().isNotEmpty ?? false)
            ? j['recording_url'].toString()
            : null,
        recordingDuration: _int(j['recording_duration']),
        recordingExpiresIn: _int(j['recording_expires']),
        recordingTime: j['recording_time']?.toString() ?? '',
      );

  bool get isCall => type == 'audio';
  bool get isChat => type == 'chat';
  bool get isMissed => status == 'missed' || status == 'declined';

  /// A call recording that can still be played.
  bool get hasRecording =>
      isCall && recordingUrl != null && recordingExpiresIn > 0;

  /// The server sent the free / Minutes / paid split.
  bool get hasBreakdown => durationSeconds >= 0;

  /// "5 min 10 sec", "45 sec", "1 hr 5 min"
  static String fmtSeconds(int s) {
    if (s <= 0) return '0 sec';
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    if (h > 0) return m > 0 ? '$h hr $m min' : '$h hr';
    if (m > 0) return sec > 0 ? '$m min $sec sec' : '$m min';
    return '$sec sec';
  }

  /// Total time of the session: "5 min 10 sec"
  String get durationLabel {
    if (isMissed) return '—';
    if (hasBreakdown) return fmtSeconds(durationSeconds);
    if (billedMinutes == 0) return '$billedSeconds sec';
    if (billedMinutes < 60) return '$billedMinutes min';
    final h = billedMinutes ~/ 60;
    final m = billedMinutes % 60;
    return m > 0 ? '$h hr $m min' : '$h hr';
  }

  /// Human readable charge: "₹120.00", or "—" when nothing was deducted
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
