import '../models/astrologer.dart';
import '../models/astrologer_profile.dart';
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

  /// Fetch full astrologer detail profile — /api/user/astrologer_profile.php
  Future<AstrologerProfile> fetchProfile() async {
    final res = await ApiClient.instance.get('/astrologer_profile.php');
    final data = res.data as Map<String, dynamic>;
    return AstrologerProfile.fromJson(data);
  }

  /// Fetch approved reviews — /api/user/reviews.php
  Future<List<Review>> fetchReviews() async {
    final res  = await ApiClient.instance.get('/reviews.php', queryParameters: {'limit': 20});
    final raw  = res.data;
    late List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map<String, dynamic>) {
      list = (raw['reviews'] ?? raw['data'] ?? []) as List<dynamic>;
    } else {
      list = [];
    }
    return list
        .map((e) => Review.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
