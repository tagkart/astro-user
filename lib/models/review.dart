class Review {
  final int id;
  final String userName;
  final String text;
  final double rating;
  final String? createdAt;
  final String? reviewCode; // R + year + 4 digits, e.g. R20261457

  const Review({
    required this.id,
    required this.userName,
    required this.text,
    required this.rating,
    this.createdAt,
    this.reviewCode,
  });

  factory Review.fromJson(Map<String, dynamic> json) => Review(
        id: json['id'] as int,
        userName: json['user_name'] as String,
        text: json['review_text'] as String,
        rating: (json['rating'] as num).toDouble(),
        createdAt: json['created_at'] as String?,
        reviewCode: json['review_code']?.toString(),
      );

  /// Static fallback reviews shown before API loads
  static const List<Review> placeholders = [
    Review(
      id: 1,
      userName: 'Priya Sharma',
      text:
          '"Astro Bhushan ji ki predictions bilkul sahi thi. Career ke baare me jo bataya sab sach hua!"',
      rating: 5,
    ),
    Review(
      id: 2,
      userName: 'Rahul Verma',
      text:
          '"Very accurate Vedic astrology reading. Got clarity about my marriage timing. Highly recommended."',
      rating: 5,
    ),
    Review(
      id: 3,
      userName: 'Sneha Patil',
      text:
          '"Vastu consultation ke baad ghar me positivity aayi. Bhushan ji very knowledgeable and patient."',
      rating: 5,
    ),
    Review(
      id: 4,
      userName: 'Amit Deshmukh',
      text:
          '"Tarot reading was spot on. He explained everything calmly. Worth every rupee."',
      rating: 5,
    ),
    Review(
      id: 5,
      userName: 'Kavita Joshi',
      text:
          '"Best astrologer I have consulted. Honest guidance, no false promises. God bless."',
      rating: 5,
    ),
  ];
}
