/// Astrologer availability + per-minute rates shown before starting chat/call.
/// Fetched fresh every time the chat screen opens.
class ChatSession {
  final bool astrologerOnline;
  final bool chatEnabled;
  final bool callEnabled;
  final double chatRatePerMinute;
  final double callRatePerMinute;
  final double urgentChatRatePerMinute; // 0 = urgent hidden
  final double urgentCallRatePerMinute; // 0 = urgent hidden
  final double walletBalance;
  final double minBalanceToStart;
  final bool isActive;      // true = chat session already running
  final bool isWaiting;     // true = request sent, waiting for admin accept
  final double billedSeconds; // seconds billed so far in current session
  final double chargedSoFar;

  const ChatSession({
    this.astrologerOnline = false,
    this.chatEnabled = true,
    this.callEnabled = true,
    this.chatRatePerMinute = 0,
    this.callRatePerMinute = 0,
    this.urgentChatRatePerMinute = 0,
    this.urgentCallRatePerMinute = 0,
    this.walletBalance = 0,
    this.minBalanceToStart = 0,
    this.isActive = false,
    this.isWaiting = false,
    this.billedSeconds = 0,
    this.chargedSoFar = 0,
  });

  factory ChatSession.fromJson(Map<String, dynamic> j) => ChatSession(
        astrologerOnline: (j['astrologer_online'] as int?) == 1,
        chatEnabled: (j['chat_enabled'] as int?) != 0,
        callEnabled: (j['call_enabled'] as int?) != 0,
        chatRatePerMinute:
            (j['chat_rate_per_minute'] as num?)?.toDouble() ?? 0,
        callRatePerMinute:
            (j['call_rate_per_minute'] as num?)?.toDouble() ?? 0,
        urgentChatRatePerMinute:
            (j['urgent_chat_rate_per_minute'] as num?)?.toDouble() ?? 0,
        urgentCallRatePerMinute:
            (j['urgent_call_rate_per_minute'] as num?)?.toDouble() ?? 0,
        walletBalance:
            (j['wallet_balance'] as num?)?.toDouble() ?? 0,
        minBalanceToStart:
            (j['min_balance_to_start'] as num?)?.toDouble() ?? 0,
        isActive: (j['is_active'] as int?) == 1,
        isWaiting: (j['is_waiting'] as int?) == 1,
        billedSeconds:
            (j['billed_seconds'] as num?)?.toDouble() ?? 0,
        chargedSoFar:
            (j['charged_so_far'] as num?)?.toDouble() ?? 0,
      );

  bool get hasUrgentChat => urgentChatRatePerMinute > 0;
  bool get hasUrgentCall => urgentCallRatePerMinute > 0;

  /// Is balance enough to start?
  bool get canStart => walletBalance >= minBalanceToStart;

  String get chatRateLabel =>
      '₹${chatRatePerMinute.toStringAsFixed(0)}/min';
  String get callRateLabel =>
      '₹${callRatePerMinute.toStringAsFixed(0)}/min';
  String get urgentChatRateLabel =>
      '₹${urgentChatRatePerMinute.toStringAsFixed(0)}/min';
  String get urgentCallRateLabel =>
      '₹${urgentCallRatePerMinute.toStringAsFixed(0)}/min';
}
