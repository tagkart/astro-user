import '../core/minutes_format.dart';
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
  final int freeSeconds; // Minutes wallet (seconds)
  final int minMinutesSeconds; // minutes needed to start without wallet money
  final bool hasBirthDetails; // DOB / time / place already saved (asked once)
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
    this.freeSeconds = 0,
    this.minMinutesSeconds = 300,
    this.hasBirthDetails = true,
    this.isActive = false,
    this.isWaiting = false,
    this.billedSeconds = 0,
    this.chargedSoFar = 0,
  });

  factory ChatSession.fromJson(Map<String, dynamic> j) {
    // Helper: server may send bool (true/false) OR int (1/0) for flag fields
    bool flag(String key, {bool def = false}) {
      final v = j[key];
      if (v == null) return def;
      if (v is bool) return v;
      if (v is int)  return v != 0;
      if (v is String) return v == '1' || v == 'true';
      return def;
    }

    // Helper: server may send num or String for numeric fields
    double dbl(String key) {
      final v = j[key];
      if (v == null) return 0;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString()) ?? 0;
    }

    return ChatSession(
      astrologerOnline:        flag('astrologer_online'),
      chatEnabled:             flag('chat_enabled', def: true),
      callEnabled:             flag('call_enabled', def: true),
      chatRatePerMinute:       dbl('chat_rate_per_minute'),
      callRatePerMinute:       dbl('call_rate_per_minute'),
      urgentChatRatePerMinute: dbl('urgent_chat_rate_per_minute'),
      urgentCallRatePerMinute: dbl('urgent_call_rate_per_minute'),
      walletBalance:           dbl('wallet_balance'),
      minBalanceToStart:       dbl('min_balance_to_start'),
      freeSeconds:             dbl('free_min_seconds').toInt(),
      hasBirthDetails: flag('has_birth_details', def: true),
      minMinutesSeconds: dbl('min_minutes_seconds') > 0
          ? dbl('min_minutes_seconds').toInt()
          : 300,
      isActive:                flag('is_active'),
      isWaiting:               flag('is_waiting'),
      billedSeconds:           dbl('billed_seconds'),
      chargedSoFar:            dbl('charged_so_far'),
    );
  }

  /// Same session, birth details now saved
  ChatSession withBirthDetails() => ChatSession(
        astrologerOnline: astrologerOnline,
        chatEnabled: chatEnabled,
        callEnabled: callEnabled,
        chatRatePerMinute: chatRatePerMinute,
        callRatePerMinute: callRatePerMinute,
        urgentChatRatePerMinute: urgentChatRatePerMinute,
        urgentCallRatePerMinute: urgentCallRatePerMinute,
        walletBalance: walletBalance,
        minBalanceToStart: minBalanceToStart,
        freeSeconds: freeSeconds,
        minMinutesSeconds: minMinutesSeconds,
        hasBirthDetails: true,
        isActive: isActive,
        isWaiting: isWaiting,
        billedSeconds: billedSeconds,
        chargedSoFar: chargedSoFar,
      );

  /// Value equality: the poll only updates the screen when something changed.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatSession &&
          astrologerOnline == other.astrologerOnline &&
          chatEnabled == other.chatEnabled &&
          callEnabled == other.callEnabled &&
          chatRatePerMinute == other.chatRatePerMinute &&
          callRatePerMinute == other.callRatePerMinute &&
          urgentChatRatePerMinute == other.urgentChatRatePerMinute &&
          urgentCallRatePerMinute == other.urgentCallRatePerMinute &&
          walletBalance == other.walletBalance &&
          minBalanceToStart == other.minBalanceToStart &&
          freeSeconds == other.freeSeconds &&
          minMinutesSeconds == other.minMinutesSeconds &&
          hasBirthDetails == other.hasBirthDetails &&
          isActive == other.isActive &&
          isWaiting == other.isWaiting &&
          billedSeconds == other.billedSeconds &&
          chargedSoFar == other.chargedSoFar;

  @override
  int get hashCode => Object.hash(
        astrologerOnline,
        chatEnabled,
        callEnabled,
        chatRatePerMinute,
        callRatePerMinute,
        urgentChatRatePerMinute,
        urgentCallRatePerMinute,
        walletBalance,
        minBalanceToStart,
        freeSeconds,
        minMinutesSeconds,
        hasBirthDetails,
        isActive,
        isWaiting,
        billedSeconds,
        chargedSoFar,
      );

  bool get hasUrgentChat => urgentChatRatePerMinute > 0;
  bool get hasUrgentCall => urgentCallRatePerMinute > 0;

  /// Is balance enough to start?
  bool get canStart =>
      walletBalance >= minBalanceToStart || freeSeconds >= minMinutesSeconds;

  /// Minutes needed to start when the wallet is low, e.g. 5
  int get minMinutesToStart => (minMinutesSeconds / 60).ceil();

  /// '  \u00B7  Minutes: 5 min' (Minutes wallet, used before money). Always shown, also '0 min'.
  String get freeMinSuffix => '  \u00B7  Minutes: ${minutesText(freeSeconds)}';

  String get chatRateLabel =>
      '₹${chatRatePerMinute.toStringAsFixed(0)}/min';
  String get callRateLabel =>
      '₹${callRatePerMinute.toStringAsFixed(0)}/min';
  String get urgentChatRateLabel =>
      '₹${urgentChatRatePerMinute.toStringAsFixed(0)}/min';
  String get urgentCallRateLabel =>
      '₹${urgentCallRatePerMinute.toStringAsFixed(0)}/min';
}
