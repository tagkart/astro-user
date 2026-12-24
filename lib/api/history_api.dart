import '../models/history_record.dart';
import 'api_client.dart';

class HistoryApi {
  HistoryApi._();
  static final HistoryApi instance = HistoryApi._();

  /// Clear the history on the user's side only (the admin keeps every record)
  Future<void> clearAll() async {
    await ApiClient.instance.post('/clear_history.php');
  }

  /// Clear ONLY the call history ('audio') or ONLY the chat history ('chat').
  /// User side only; the admin keeps every record.
  Future<void> clear(String type) async {
    await ApiClient.instance.post('/clear_history.php', data: {'type': type});
  }

  /// Fetch consultation history — calls and chat sessions
  /// with time + price deducted (like the website user section).
  /// [type] filter: null = all, 'audio' = calls, 'chat' = chats
  Future<List<HistoryRecord>> fetch({
    String? type,
    int page = 1,
  }) async {
    final res = await ApiClient.instance.get(
      '/history.php',
      queryParameters: {
        if (type != null) 'type': type,
        'page': page,
      },
    );
    // Server may return plain List OR { records/data/history: [...] }
    final raw = res.data;
    late List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map<String, dynamic>) {
      list = (raw['records'] ?? raw['history'] ?? raw['data'] ?? []) as List<dynamic>;
    } else {
      list = [];
    }
    return list
        .map((e) => HistoryRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
