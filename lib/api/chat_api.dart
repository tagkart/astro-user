import 'dart:io';
import 'package:dio/dio.dart';
import '../models/chat_session.dart';
import '../models/message.dart';
import '../core/chat_presence.dart';
import 'api_client.dart';

class ChatApi {
  ChatApi._();
  static final ChatApi instance = ChatApi._();

  /// Birth details (saved once; sent to the astrologer with every chat / call)
  Future<Map<String, dynamic>> fetchBirthDetails() async {
    final res = await ApiClient.instance.get('/birth_details.php');
    return res.data as Map<String, dynamic>;
  }

  Future<void> saveBirthDetails({
    required String dob, // YYYY-MM-DD
    required int hour, // 1-12
    required int minute,
    required String ampm, // AM | PM
    required String country,
    required String state,
    required String city,
  }) async {
    await ApiClient.instance.post('/birth_details.php', data: {
      'dob': dob,
      'hour': hour,
      'minute': minute,
      'ampm': ampm,
      'country': country,
      'state': state,
      'city': city,
    });
  }

  /// Has this user already given feedback? (asked only once)
  Future<bool> hasReviewed() async {
    final res = await ApiClient.instance.get('/review.php');
    final d = res.data;
    return d is Map && (d['reviewed'] == true || d['reviewed'] == 1);
  }

  Future<void> submitReview({required int rating, required String comment}) async {
    await ApiClient.instance
        .post('/review.php', data: {'rating': rating, 'comment': comment});
  }

  /// Clear the chat on the user's side only (the admin keeps every message)
  Future<void> clearChat() async {
    await ApiClient.instance.post('/clear_chat.php');
  }

  /// Fetch current session state — rates, wallet, online status,
  /// isActive, isWaiting, billedSeconds, chargedSoFar.
  Future<ChatSession> fetchSession() async {
    final res = await ApiClient.instance.get('/chat_session.php');
    final raw = res.data;
    final map = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    return ChatSession.fromJson(map);
  }

  /// Fetch chat messages (polling — pass lastId for new only)
  Future<List<Message>> fetchMessages({int? lastId}) async {
    final res = await ApiClient.instance.get(
      '/messages.php',
      queryParameters: {
        if (lastId != null) 'after_id': lastId,
        // Chat on screen: the server sends no push for these messages
        if (ChatPresence.viewing) 'viewing': 1,
      },
    );
    // Server may return plain List OR { messages: [...] }
    final raw = res.data;
    late List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map<String, dynamic>) {
      list = (raw['messages'] ?? raw['data'] ?? []) as List<dynamic>;
    } else {
      list = [];
    }
    return list
        .map((e) => Message.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Send a text message
  Future<void> sendText(String text) async {
    await ApiClient.instance.post('/send_message.php', data: {
      'message': text,
      'type': 'text',
    });
  }

  /// Send an image file
  Future<void> sendImage(File file) async {
    final form = FormData.fromMap({
      'type': 'image',
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split('/').last,
      ),
    });
    await ApiClient.instance.post('/send_message.php', data: form);
  }

  /// Send a PDF/document file
  Future<void> sendFile(File file) async {
    final form = FormData.fromMap({
      'type': 'file',
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split('/').last,
      ),
    });
    await ApiClient.instance.post('/send_message.php', data: form);
  }

  /// Start a chat session.
  /// [urgent] = true when astrologer is offline but urgent mode is on.
  /// Returns error message from server or null on success.
  Future<String?> startChat({bool urgent = false}) async {
    try {
      await ApiClient.instance.post('/start_chat.php', data: {
        'urgent': urgent ? 1 : 0,
      });
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// Cancel a pending chat request (admin still ringing).
  /// stop_chat.php cancels ringing requests and stops the admin's ring.
  Future<void> cancelRequest() async {
    await ApiClient.instance.post('/stop_chat.php');
  }

  /// Stop (end) the current chat session.
  Future<void> stopChat() async {
    await ApiClient.instance.post('/stop_chat.php');
  }

  /// Ring the astrologer for an audio call.
  /// Throws [AppException] with the server message (offline, low balance...).
  Future<CallRequest> requestCall({bool urgent = false}) async {
    final res = await ApiClient.instance.post('/request_call.php', data: {
      'urgent': urgent ? 1 : 0,
    });
    final raw = res.data;
    return CallRequest.fromJson(
        raw is Map<String, dynamic> ? raw : <String, dynamic>{});
  }

  /// Poll a call: ringing / accepted (+ live billing) / declined / ended.
  /// While accepted this is also the billing heartbeat.
  Future<CallStatus> callStatus(int requestId) async {
    final res = await ApiClient.instance.get('/call_status.php',
        queryParameters: {'request_id': requestId});
    final raw = res.data;
    return CallStatus.fromJson(
        raw is Map<String, dynamic> ? raw : <String, dynamic>{});
  }

  /// Hang up (live) or give up (ringing). Charges the last seconds.
  Future<void> endCall(int requestId) async {
    await ApiClient.instance
        .post('/end_call.php', data: {'request_id': requestId});
  }
}

// ── Call models ───────────────────────────────────────────────────────────────

int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double _dbl(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// Response of request_call.php
class CallRequest {
  final int requestId;
  final String roomId;
  final String token;
  final int appId;
  final String userId;

  const CallRequest({
    required this.requestId,
    required this.roomId,
    required this.token,
    required this.appId,
    required this.userId,
  });

  factory CallRequest.fromJson(Map<String, dynamic> j) => CallRequest(
        requestId: _int(j['request_id']),
        roomId: (j['room_id'] ?? j['channel'] ?? '').toString(),
        token: (j['token'] ?? '').toString(),
        appId: _int(j['app_id']),
        userId: (j['user_id'] ?? '').toString(),
      );
}

/// Response of call_status.php
class CallStatus {
  final String status; // ringing | accepted | declined | ended | missed | none
  final String? reason; // low_balance | disconnected (when the server ended it)
  final int elapsedSeconds;
  final double totalCharged;
  final int freeSeconds;
  final double ratePerMinute;
  final double balance;
  final int minutesUsed; // Minutes wallet seconds used in this call so far
  final int minutesLeft; // Minutes wallet seconds still left
  final String roomId;
  final String token;
  final int appId;
  final String userId;

  const CallStatus({
    required this.status,
    this.reason,
    this.elapsedSeconds = 0,
    this.totalCharged = 0,
    this.freeSeconds = 60,
    this.ratePerMinute = 0,
    this.balance = 0,
    this.minutesUsed = 0,
    this.minutesLeft = 0,
    this.roomId = '',
    this.token = '',
    this.appId = 0,
    this.userId = '',
  });

  bool get isRinging => status == 'ringing' || status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isOver => !isRinging && !isAccepted;

  factory CallStatus.fromJson(Map<String, dynamic> j) => CallStatus(
        status: (j['status'] ?? 'none').toString(),
        reason: j['reason']?.toString(),
        elapsedSeconds: _int(j['elapsed_seconds']),
        totalCharged: _dbl(j['total_charged']),
        freeSeconds: j['free_seconds'] == null ? 60 : _int(j['free_seconds']),
        ratePerMinute: _dbl(j['rate_per_minute']),
        balance: _dbl(j['balance']),
        minutesUsed: _int(j['free_min_used']),
        minutesLeft: _int(j['free_min_left']),
        roomId: (j['room_id'] ?? '').toString(),
        token: (j['token'] ?? '').toString(),
        appId: _int(j['app_id']),
        userId: (j['user_id'] ?? '').toString(),
      );
}
