import '../models/astrologer.dart';
import '../models/review.dart';
import 'api_client.dart';

class HomeApi {
  HomeApi._();
  static final HomeApi instance = HomeApi._();

  /// Fetch astrologer profile, rates, DP URL, banner URL — from /api/user/astrologer_info.php
  Future<AstrologerInfo> fetchAstrologerInfo() async {
    final res = await ApiClient.instance.get('/astrologer_info.php');
    final data = res.data as Map<String, dynamic>;
    // API wraps in { ok:true, ...fields } — strip ok key
    return AstrologerInfo.fromJson(data);
  }

  /// Fetch approved reviews — /api/user/reviews.php
  /// API returns { ok:true, reviews:[...] }
  Future<List<Review>> fetchReviews() async {
    final res  = await ApiClient.instance.get('/reviews.php');
    final data = res.data as Map<String, dynamic>;
    final list = data['reviews'] as List<dynamic>? ?? [];
    return list
        .map((e) => Review.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
