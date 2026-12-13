import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/video_api.dart';
import '../models/video.dart';

class VideoState {
  final List<VideoItem> top;
  final List<VideoItem> items;
  final int page;
  final bool hasMore;
  final bool isLoading;      // first load / refresh
  final bool isLoadingMore;  // next page
  final String? error;

  const VideoState({
    this.top = const [],
    this.items = const [],
    this.page = 0,
    this.hasMore = true,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
  });

  VideoState copyWith({
    List<VideoItem>? top,
    List<VideoItem>? items,
    int? page,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    bool clearError = false,
  }) =>
      VideoState(
        top: top ?? this.top,
        items: items ?? this.items,
        page: page ?? this.page,
        hasMore: hasMore ?? this.hasMore,
        isLoading: isLoading ?? this.isLoading,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        error: clearError ? null : (error ?? this.error),
      );
}

class VideoNotifier extends StateNotifier<VideoState> {
  VideoNotifier() : super(const VideoState());

  /// First page (also pull-to-refresh)
  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final p = await VideoApi.instance.fetch(page: 1);
      state = VideoState(
        top: p.top,
        items: p.items,
        page: 1,
        hasMore: p.hasMore,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Next page — called when the list is scrolled near the end
  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true, clearError: true);
    try {
      final p = await VideoApi.instance.fetch(page: state.page + 1);
      state = state.copyWith(
        items: [...state.items, ...p.items],
        page: state.page + 1,
        hasMore: p.hasMore,
        isLoadingMore: false,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.toString());
    }
  }

  void clearError() => state = state.copyWith(clearError: true);
}

final videoProvider = StateNotifierProvider<VideoNotifier, VideoState>(
  (_) => VideoNotifier(),
);
