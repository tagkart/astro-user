import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/home_api.dart';
import '../models/astrologer.dart';
import '../models/review.dart';

// ── State ─────────────────────────────────────────────────────────────────────
class HomeState {
  final AstrologerInfo astrologer;
  final List<Review> reviews;
  final bool isLoading;
  final String? error;

  const HomeState({
    this.astrologer = AstrologerInfo.placeholder,
    this.reviews = const [],
    this.isLoading = false,
    this.error,
  });

  HomeState copyWith({
    AstrologerInfo? astrologer,
    List<Review>? reviews,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      HomeState(
        astrologer: astrologer ?? this.astrologer,
        reviews: reviews ?? this.reviews,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────
class HomeNotifier extends StateNotifier<HomeState> {
  HomeNotifier() : super(const HomeState()) {
    fetch();
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        HomeApi.instance.fetchAstrologerInfo(),
        HomeApi.instance.fetchReviews(),
      ]);
      state = state.copyWith(
        astrologer: results[0] as AstrologerInfo,
        reviews: results[1] as List<Review>,
        isLoading: false,
      );
    } catch (e) {
      // Fail gracefully — show placeholders
      state = state.copyWith(
        isLoading: false,
        reviews: Review.placeholders,
      );
    }
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────
final homeProvider = StateNotifierProvider<HomeNotifier, HomeState>(
  (_) => HomeNotifier(),
);
