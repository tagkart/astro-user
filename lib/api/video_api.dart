import '../models/video.dart';
import 'api_client.dart';

class VideoApi {
  VideoApi._();
  static final VideoApi instance = VideoApi._();

  /// One page of videos. Page 1 also carries the Top 5.
  Future<VideoPage> fetch({int page = 1}) async {
    final res = await ApiClient.instance
        .get('/videos.php', queryParameters: {'page': page});
    final data = res.data;
    if (data is! Map<String, dynamic>) return const VideoPage();

    List<VideoItem> parse(dynamic raw) => raw is List
        ? raw
            .whereType<Map<String, dynamic>>()
            .map(VideoItem.fromJson)
            .toList()
        : <VideoItem>[];

    return VideoPage(
      top: parse(data['top']),
      items: parse(data['items']),
      hasMore: data['has_more'] == true || data['has_more'] == 1,
    );
  }
}
