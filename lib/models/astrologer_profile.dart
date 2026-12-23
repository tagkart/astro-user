/// Data model for the astrologer full-profile detail screen.
class ExpertiseItem {
  final String icon;
  final String name;
  final String subtitle;
  const ExpertiseItem(
      {required this.icon, required this.name, required this.subtitle});
  factory ExpertiseItem.fromJson(Map<String, dynamic> j) => ExpertiseItem(
        icon: j['icon']?.toString() ?? 'star',
        name: j['name']?.toString() ?? '',
        subtitle: j['subtitle']?.toString() ?? '',
      );
}

class JourneyStep {
  final String title;
  final String desc;
  const JourneyStep({required this.title, required this.desc});
  factory JourneyStep.fromJson(Map<String, dynamic> j) => JourneyStep(
        title: j['title']?.toString() ?? '',
        desc: j['desc']?.toString() ?? '',
      );
}

class FaqItem {
  final String q;
  final String a;
  const FaqItem({required this.q, required this.a});
  factory FaqItem.fromJson(Map<String, dynamic> j) => FaqItem(
        q: j['q']?.toString() ?? '',
        a: j['a']?.toString() ?? '',
      );
}

class AstrologerProfile {
  // Hero
  final String name;
  final String fullName;
  final String title;
  final String specialtiesLine;
  final int experienceYears;
  final String languages;
  final double rating;
  final int totalConsultations;
  final int practiceAreas;
  final int languageCount;
  final String? profilePhoto;
  final bool isVerified;
  // About
  final String about;
  // Expertise 2-col grid
  final List<ExpertiseItem> expertise;
  // Journey numbered timeline
  final List<JourneyStep> journey;
  // Qualifications
  final List<JourneyStep> qualifications;
  // Achievements
  final String achievements;
  // Consultation
  final double chatRate;
  final double callRate;
  final bool chatEnabled;
  final bool callEnabled;
  final bool isOnline;
  final List<String> whyConsult;
  // FAQ
  final List<FaqItem> faq;

  const AstrologerProfile({
    this.name = 'Astro Bhushan',
    this.fullName = 'Suryakant Lawange',
    this.title = "India's Most Trusted Astrologer",
    this.specialtiesLine = 'Vedic Astrologer | KP Astrology | Vastu Consultant',
    this.experienceYears = 20,
    this.languages = 'Hindi · Marathi · English',
    this.rating = 4.9,
    this.totalConsultations = 20000,
    this.practiceAreas = 7,
    this.languageCount = 3,
    this.profilePhoto,
    this.isVerified = true,
    this.about = '',
    this.expertise = const [],
    this.journey = const [],
    this.qualifications = const [],
    this.achievements = '',
    this.chatRate = 105,
    this.callRate = 105,
    this.chatEnabled = true,
    this.callEnabled = true,
    this.isOnline = false,
    this.whyConsult = const [],
    this.faq = const [],
  });

  static List<T> _list<T>(dynamic raw, T Function(Map<String, dynamic>) f) {
    if (raw is! List) return [];
    return raw.whereType<Map<String, dynamic>>().map(f).toList();
  }

  // Fallbacks so every section of the profile screen always has content,
  // even before the admin fills the same section in the panel.
  static const List<ExpertiseItem> _defExpertise = [
    ExpertiseItem(icon: 'wb_sunny', name: 'Vedic Astrology', subtitle: 'Parashari System'),
    ExpertiseItem(icon: 'radar', name: 'KP Astrology', subtitle: 'Krishnamurti Paddhati'),
    ExpertiseItem(icon: 'menu_book', name: 'Laal Kitab', subtitle: 'Remedial Astrology'),
    ExpertiseItem(icon: 'home', name: 'Vastu Shastra', subtitle: 'Residential & Commercial'),
    ExpertiseItem(icon: 'style', name: 'Tarot Reading', subtitle: 'Tarot Guidance'),
    ExpertiseItem(icon: 'tag', name: 'Numerology', subtitle: 'Number Analysis'),
    ExpertiseItem(icon: 'back_hand', name: 'Palmistry', subtitle: 'Palm Reading'),
  ];
  static const List<JourneyStep> _defJourney = [
    JourneyStep(title: 'Astrology Education', desc: 'Formal study of Parashari and KP astrology systems.'),
    JourneyStep(title: 'Professional Practice', desc: 'Over two decades of consultation practice across India and abroad.'),
    JourneyStep(title: 'Specialization', desc: 'Advanced predictive work in Vedic, KP and Laal Kitab methods.'),
  ];
  static const List<JourneyStep> _defQualifications = [
    JourneyStep(title: 'Academic Qualification', desc: 'BE Mechanical'),
    JourneyStep(title: 'Professional Astrology Training', desc: 'Certified training in Vedic and KP astrology systems.'),
  ];
  static const List<String> _defWhyConsult = [
    'Traditional astrology knowledge',
    'Multiple astrology methodologies',
    'Consultation in three languages',
    'Transparent per-minute pricing',
    'Personalized consultation approach',
  ];
  static const List<FaqItem> _defFaq = [
    FaqItem(q: 'Which astrology systems do you practice?', a: 'Vedic, Parashari, KP and Laal Kitab, along with the other services listed on this page.'),
    FaqItem(q: 'Can I consult in Marathi?', a: 'Yes, Marathi, Hindi and English consultations are offered.'),
    FaqItem(q: 'How is consultation charged?', a: 'Charged per minute at the rates shown in Consultation Services.'),
  ];
  static String _orAbout(String v, String fallback) => v.trim().isEmpty ? fallback : v;
  static List<T> _or<T>(List<T> v, List<T> fallback) => v.isEmpty ? fallback : v;

  static List<String> _strings(dynamic raw) {
    if (raw is List) return raw.map((e) => e.toString()).toList();
    if (raw is String && raw.isNotEmpty) {
      return raw.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    return [];
  }

  factory AstrologerProfile.fromJson(Map<String, dynamic> j) => AstrologerProfile(
        name: j['name']?.toString() ?? 'Astro Bhushan',
        fullName: j['full_name']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        specialtiesLine: j['specialties_line']?.toString() ?? '',
        experienceYears: (j['experience_years'] as num?)?.toInt() ?? 20,
        languages: j['languages']?.toString() ?? '',
        rating: (j['rating'] as num?)?.toDouble() ?? 4.9,
        totalConsultations: (j['total_consultations'] as num?)?.toInt() ?? 20000,
        practiceAreas: (j['practice_areas'] as num?)?.toInt() ?? 7,
        languageCount: (j['language_count'] as num?)?.toInt() ?? 3,
        profilePhoto: j['profile_photo']?.toString(),
        isVerified: j['is_verified'] == true || j['is_verified'] == 1,
        about: _orAbout(j['about']?.toString() ?? '',
            'Astro Bhushan (Suryakant Lawange) is a Vedic astrologer with over 20 years of practice, guiding clients through astrology, Tarot and Vastu consultations in Hindi, Marathi and English.'),
        expertise: _or(_list(j['expertise'], ExpertiseItem.fromJson), _defExpertise),
        journey: _or(_list(j['journey'], JourneyStep.fromJson), _defJourney),
        qualifications: _or(_list(j['qualifications'], JourneyStep.fromJson), _defQualifications),
        achievements: j['achievements']?.toString() ?? '',
        chatRate: (j['chat_rate'] as num?)?.toDouble() ?? 105,
        callRate: (j['call_rate'] as num?)?.toDouble() ?? 105,
        chatEnabled: j['chat_enabled'] == true || j['chat_enabled'] == 1,
        callEnabled: j['call_enabled'] == true || j['call_enabled'] == 1,
        isOnline: j['is_online'] == true || j['is_online'] == 1,
        whyConsult: _or(_strings(j['why_consult']), _defWhyConsult),
        faq: _or(_list(j['faq'], FaqItem.fromJson), _defFaq),
      );
}
