/// One YouTube video added by the admin (website admin -> Videos).
class VideoItem {
  final int id;
  final String title;
  final String thumbnailUrl;
  final String videoUrl; // https://www.youtube.com/watch?v=...
  final bool isTop;

  const VideoItem({
    required this.id,
    required this.title,
    required this.thumbnailUrl,
    required this.videoUrl,
    this.isTop = false,
  });

  factory VideoItem.fromJson(Map<String, dynamic> j) => VideoItem(
        id: (j['id'] as num).toInt(),
        title: j['title']?.toString() ?? '',
        thumbnailUrl: j['thumbnail_url']?.toString() ?? '',
        videoUrl: j['video_url']?.toString() ?? '',
        isTop: j['is_top'] == true || j['is_top'] == 1,
      );
}

/// One page from /videos.php
class VideoPage {
  final List<VideoItem> top; // Top 5 (page 1 only)
  final List<VideoItem> items;
  final bool hasMore;

  const VideoPage({
    this.top = const [],
    this.items = const [],
    this.hasMore = false,
  });
}
