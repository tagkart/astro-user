import 'dart:io';
import 'package:dio/dio.dart';
import '../models/chat_session.dart';
import '../models/message.dart';
import 'api_client.dart';

class ChatApi {
  ChatApi._();
  static final ChatApi instance = ChatApi._();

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
      queryParameters: lastId != null ? {'after_id': lastId} : null,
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

  /// Cancel a pending chat request (while admin is ringing / waiting).
  Future<void> cancelRequest() async {
    await ApiClient.instance.post('/cancel_chat_request.php');
  }

  /// Stop (end) the current chat session.
  Future<void> stopChat() async {
    await ApiClient.instance.post('/stop_chat.php');
  }

  /// Request an audio call.
  /// Returns the backend response: { ok, room_id, channel, app_id, token, user_id, status }.
  Future<Map<String, dynamic>> requestCall({bool urgent = false}) async {
    final res = await ApiClient.instance.post('/request_call.php', data: {
      'urgent': urgent ? 1 : 0,
    });
    return res.data as Map<String, dynamic>;
  }
}
