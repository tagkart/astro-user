class AstrologerInfo {
  final String name;
  final String bio;
  final String specialties;
  final double rating;
  final int totalConsultations;
  final bool isOnline;
  final double chatRatePerMinute;
  final double callRatePerMinute;
  final bool chatEnabled;
  final bool callEnabled;

  /// Admin's profile picture URL — shown everywhere (home card, chat header)
  final String? profileImageUrl;

  /// Admin-managed promotional banner image shown at top of home page
  /// (same as website homepage banner)
  final String? bannerImageUrl;

  /// Banner headline text (admin-managed)
  final String bannerTitle;

  /// Banner sub-text (admin-managed)
  final String bannerSubtitle;

  const AstrologerInfo({
    required this.name,
    required this.bio,
    required this.specialties,
    required this.rating,
    required this.totalConsultations,
    required this.isOnline,
    required this.chatRatePerMinute,
    required this.callRatePerMinute,
    required this.chatEnabled,
    required this.callEnabled,
    this.profileImageUrl,
    this.bannerImageUrl,
    this.bannerTitle = 'Get Personalized Guidance Today',
    this.bannerSubtitle = 'Vedic Astrology · Tarot · Vastu · Numerology',
  });

  factory AstrologerInfo.fromJson(Map<String, dynamic> json) => AstrologerInfo(
        name: json['name'] as String? ?? 'Astro Bhushan',
        bio: json['bio'] as String? ?? '',
        specialties: json['specialties'] as String? ?? '',
        rating: (json['rating'] as num?)?.toDouble() ?? 4.9,
        totalConsultations: json['total_consultations'] as int? ?? 20000,
        isOnline: json['is_online'] == true || json['is_online'] == 1,
        chatRatePerMinute:
            (json['chat_rate_per_minute'] as num?)?.toDouble() ?? 0,
        callRatePerMinute:
            (json['call_rate_per_minute'] as num?)?.toDouble() ?? 0,
        chatEnabled: json['chat_enabled'] != false && json['chat_enabled'] != 0,
        callEnabled: json['call_enabled'] != false && json['call_enabled'] != 0,
        profileImageUrl: json['profile_image_url'] as String?,
        bannerImageUrl: json['banner_image_url'] as String?,
        bannerTitle: json['banner_title'] as String? ??
            'Get Personalized Guidance Today',
        bannerSubtitle: json['banner_subtitle'] as String? ??
            'Vedic Astrology · Tarot · Vastu · Numerology',
      );

  /// Fallback placeholder used before API loads
  static const AstrologerInfo placeholder = AstrologerInfo(
    name: 'Astro Bhushan',
    bio: "India's Most Trusted Astrologer",
    specialties: 'Vedic Astrology · Tarot · Vastu · Numerology',
    rating: 4.9,
    totalConsultations: 20000,
    isOnline: false,
    chatRatePerMinute: 0,
    callRatePerMinute: 0,
    chatEnabled: true,
    callEnabled: true,
    bannerTitle: 'Get Personalized Guidance Today',
    bannerSubtitle: 'Vedic Astrology · Tarot · Vastu · Numerology',
  );
}
