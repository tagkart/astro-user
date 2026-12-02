import '../models/history_record.dart';
import 'api_client.dart';

class HistoryApi {
  HistoryApi._();
  static final HistoryApi instance = HistoryApi._();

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
    final list = res.data as List<dynamic>;
    return list
        .map((e) => HistoryRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
