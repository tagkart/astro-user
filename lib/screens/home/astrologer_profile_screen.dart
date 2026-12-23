import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../api/home_api.dart';
import '../../core/app_colors.dart';
import '../../widgets/blue_tick.dart';
import '../../core/app_text_styles.dart';
import '../../core/constants.dart';
import '../../models/astrologer_profile.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_action_provider.dart';
import '../../providers/home_provider.dart';

// ── Colors matching the design (screenshots) ─────────────────────────────────
const _navy = Color(0xFF1A1A2E);     // dark hero card
const _gold = Color(0xFFD4A843);     // name / accent
const _cardBg = Color(0xFFF8F6F0);  // warm off-white card
const _border = Color(0xFFE8E4D8);  // subtle warm border
const _green = Color(0xFF198754);    // "Available" badge / Consult Now

// ── Provider ─────────────────────────────────────────────────────────────────
final _profileProvider = FutureProvider.autoDispose<AstrologerProfile>(
  (_) => HomeApi.instance.fetchProfile(),
);

class AstrologerProfileScreen extends ConsumerWidget {
  const AstrologerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
    final async = ref.watch(_profileProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      // ── Sticky bottom bar: Chat + Call ───────────────────────────────────
      bottomNavigationBar: async.whenData((p) => _StickyBar(profile: p)).valueOrNull,
      body: async.when(
        loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.primary)),
        error: (e, _) => Center(child: Text('Could not load profile: $e')),
        data: (p) => _ProfileBody(profile: p),
      ),
    );
  }
}

// ── Main scrollable body ──────────────────────────────────────────────────────
class _ProfileBody extends ConsumerWidget {
  final AstrologerProfile profile;
  const _ProfileBody({required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(isAuthenticatedProvider);
    final p = profile;

    return CustomScrollView(
      slivers: [
        // ── Transparent app bar over the navy hero card ──────────────────
        SliverAppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          pinned: false,
          floating: true,
          leading: IconButton(
            icon: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.arrow_back_rounded,
                  color: Colors.white, size: 20),
            ),
            onPressed: () => context.pop(),
          ),
        ),

        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─────────────────────────────────────────────────────────────
              // 1. HERO CARD (dark navy)
              // ─────────────────────────────────────────────────────────────
              _HeroCard(p: p),

              const SizedBox(height: 16),

              // ─────────────────────────────────────────────────────────────
              // 2. ABOUT (always shown; API/model always provides text)
              // ─────────────────────────────────────────────────────────────
              _Section(
                title: 'About ${p.name}',
                child: Text(p.about,
                    style: AppTextStyles.bodyMedium
                        .copyWith(color: const Color(0xFF4A4A4A))),
              ),
              const SizedBox(height: 12),

              // ─────────────────────────────────────────────────────────────
              // 3. AREAS OF EXPERTISE (2-col grid)
              // ─────────────────────────────────────────────────────────────
              if (p.expertise.isNotEmpty) ...[
                _Section(
                  title: 'Areas of Expertise',
                  child: _ExpertiseGrid(items: p.expertise),
                ),
                const SizedBox(height: 12),
              ],

              // ─────────────────────────────────────────────────────────────
              // 4. PROFESSIONAL JOURNEY
              // ─────────────────────────────────────────────────────────────
              if (p.journey.isNotEmpty) ...[
                _Section(
                  title: 'Professional Journey',
                  child: _Timeline(steps: p.journey),
                ),
                const SizedBox(height: 12),
              ],

              // ─────────────────────────────────────────────────────────────
              // 5. QUALIFICATIONS & CERTIFICATIONS
              // ─────────────────────────────────────────────────────────────
              if (p.qualifications.isNotEmpty) ...[
                _Section(
                  title: 'Qualifications & Certifications',
                  child: _CardList(items: p.qualifications),
                ),
                const SizedBox(height: 12),
              ],

              // ─────────────────────────────────────────────────────────────
              // 6. ACHIEVEMENTS (shown only when filled)
              // ─────────────────────────────────────────────────────────────
              if (p.achievements.isNotEmpty) ...[
                _Section(
                  title: 'Achievements & Recognition',
                  child: Text(p.achievements,
                      style: AppTextStyles.bodyMedium
                          .copyWith(color: const Color(0xFF4A4A4A))),
                ),
                const SizedBox(height: 12),
              ],

              // ─────────────────────────────────────────────────────────────
              // 7. CONSULTATION SERVICES + WHY CONSULT
              // ─────────────────────────────────────────────────────────────
              _Section(
                title: 'Consultation Services',
                child: _ConsultationCard(p: p, loggedIn: loggedIn),
              ),
              const SizedBox(height: 12),

              if (p.whyConsult.isNotEmpty) ...[
                _Section(
                  title: 'Why Consult ${p.name}?',
                  child: _WhyList(items: p.whyConsult),
                ),
                const SizedBox(height: 12),
              ],

              // ─────────────────────────────────────────────────────────────
              // 8. FAQ
              // ─────────────────────────────────────────────────────────────
              if (p.faq.isNotEmpty) ...[
                _Section(
                  title: 'Frequently Asked Questions',
                  child: _FaqList(items: p.faq),
                ),
                const SizedBox(height: 12),
              ],

              // ─────────────────────────────────────────────────────────────
              // BOTTOM CTA  (dark navy card — matches screenshot)
              // ─────────────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: _navy,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Your Questions Deserve Personal Attention',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: _gold,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Connect with ${p.name} for a personalized consultation.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13,
                          color: Colors.white.withOpacity(0.85),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () =>
                              context.go(loggedIn ? '/chat' : '/login'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                            foregroundColor: Colors.white,
                            padding:
                                const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30)),
                            elevation: 0,
                            textStyle: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Consult Now'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Footer links — sticky bar handles the actual action
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _footerLink(context, '© Astro Bhushan', null),
                    const _Dot(),
                    _footerLink(context, 'Privacy Policy', '/privacy'),
                    const _Dot(),
                    _footerLink(context, 'Terms & Conditions', '/terms'),
                  ],
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ],
    );
  }

  Widget _footerLink(BuildContext context, String label, String? route) {
    return GestureDetector(
      onTap: route != null ? () => context.push(route) : null,
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: 'Poppins',
          fontSize: 11,
          color: Color(0xFF888888),
        ),
      ),
    );
  }
}

// ── Hero card ─────────────────────────────────────────────────────────────────
class _HeroCard extends StatelessWidget {
  final AstrologerProfile p;
  const _HeroCard({required this.p});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 60, 20, 24),
      decoration: const BoxDecoration(
        color: _navy,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          // Photo
          Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold, width: 2.5),
                  color: AppColors.primaryLight,
                ),
                child: ClipOval(child: _Photo(url: p.profilePhoto)),
              ),
              if (p.isVerified)
                Positioned(
                  bottom: -2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: _green,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Verified Profile',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // Name
          Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
            Text(p.name, style: const TextStyle(fontFamily: 'Poppins', fontSize: 22, fontWeight: FontWeight.w800, color: _gold)),
            if(p.isVerified)...[const SizedBox(width: 6), const BlueTick(size: 20)],
          ]),
          if (p.fullName.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(p.fullName,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 13,
                  color: Colors.white.withOpacity(0.8),
                )),
          ],
          const SizedBox(height: 6),
          // Specialties line
          Text(
            p.specialtiesLine,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12.5,
              color: Colors.white.withOpacity(0.75),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          // Badges
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (p.experienceYears > 0)
                _HeroBadge('${p.experienceYears}+ Years Experience',
                    bg: AppColors.primary),
              if (p.languages.isNotEmpty)
                _HeroBadge(p.languages, bg: Colors.white.withOpacity(0.12),
                    fg: Colors.white),
            ],
          ),
          const SizedBox(height: 20),
          // Stats row
          Divider(color: Colors.white.withOpacity(0.15), height: 1),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _Stat(
                  value: '${p.experienceYears}+',
                  label: 'Years\nExperience'),
              _vDivider(),
              _Stat(
                  value: '${p.practiceAreas}',
                  label: 'Practice\nAreas'),
              _vDivider(),
              _Stat(
                  value: '${p.languageCount}',
                  label: 'Languages'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vDivider() => Container(
        height: 36,
        width: 1,
        color: Colors.white.withOpacity(0.18),
      );
}

class _HeroBadge extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  const _HeroBadge(this.text, {required this.bg, this.fg = Colors.white});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg)),
      );
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(value,
              style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _gold)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11,
                color: Colors.white.withOpacity(0.65),
                height: 1.3,
              )),
        ],
      );
}

// ── Generic section wrapper (white card with section heading) ─────────────────
class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1A1A2E),
                  )),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      );
}

// ── Areas of expertise 2-col grid ─────────────────────────────────────────────
class _ExpertiseGrid extends StatelessWidget {
  final List<ExpertiseItem> items;
  const _ExpertiseGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      rows.add(Row(
        children: [
          Expanded(child: _ExpertiseTile(item: items[i])),
          const SizedBox(width: 10),
          i + 1 < items.length
              ? Expanded(child: _ExpertiseTile(item: items[i + 1]))
              : const Expanded(child: SizedBox()),
        ],
      ));
      if (i + 2 < items.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }
}

class _ExpertiseTile extends StatelessWidget {
  final ExpertiseItem item;
  const _ExpertiseTile({required this.item});

  static const _iconMap = {
    'wb_sunny': Icons.wb_sunny_outlined,
    'radar': Icons.radar_outlined,
    'menu_book': Icons.menu_book_outlined,
    'home': Icons.home_outlined,
    'style': Icons.style_outlined,
    'tag': Icons.tag_outlined,
    'back_hand': Icons.back_hand_outlined,
    'star': Icons.star_outline_rounded,
    'self_improvement': Icons.self_improvement_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final icon = _iconMap[item.icon] ?? Icons.auto_awesome_outlined;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: _gold),
          const SizedBox(height: 6),
          Text(item.name,
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1A1A2E),
              )),
          const SizedBox(height: 2),
          Text(item.subtitle,
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11.5,
                color: Color(0xFF777777),
              )),
        ],
      ),
    );
  }
}

// ── Professional journey numbered timeline ────────────────────────────────────
class _Timeline extends StatelessWidget {
  final List<JourneyStep> steps;
  const _Timeline({required this.steps});

  @override
  Widget build(BuildContext context) => Column(
        children: steps.asMap().entries.map((e) {
          final i = e.key;
          final s = e.value;
          return Padding(
            padding: EdgeInsets.only(bottom: i < steps.length - 1 ? 14 : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Number circle + vertical line
                Column(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1A2E),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text('${i + 1}',
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            )),
                      ),
                    ),
                    if (i < steps.length - 1)
                      Container(
                        width: 2,
                        height: 36,
                        color: const Color(0xFFE0D8C8),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.title,
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A1A2E),
                            )),
                        const SizedBox(height: 2),
                        Text(s.desc,
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 12,
                              color: Color(0xFF777777),
                              height: 1.4,
                            )),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      );
}

// ── Qualifications: title+desc card list ─────────────────────────────────────
class _CardList extends StatelessWidget {
  final List<JourneyStep> items;
  const _CardList({required this.items});

  @override
  Widget build(BuildContext context) => Column(
        children: items.asMap().entries.map((e) {
          final i = e.key;
          final s = e.value;
          return Container(
            margin: EdgeInsets.only(bottom: i < items.length - 1 ? 10 : 0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.title,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1A1A2E),
                    )),
                const SizedBox(height: 3),
                Text(s.desc,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 12,
                      color: Color(0xFF777777),
                      height: 1.4,
                    )),
              ],
            ),
          );
        }).toList(),
      );
}

// ── Consultation services card ────────────────────────────────────────────────
class _ConsultationCard extends StatelessWidget {
  final AstrologerProfile p;
  final bool loggedIn;
  const _ConsultationCard({required this.p, required this.loggedIn});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          // Audio Call row
          if (p.callEnabled) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.phone_outlined, size: 20, color: _gold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Audio Consultation',
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A1A2E),
                            )),
                        const SizedBox(height: 2),
                        Text('One-to-one audio consultation with ${p.name}.',
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 11.5,
                              color: Color(0xFF777777),
                            )),
                      ],
                    ),
                  ),
                  Text(
                    '₹${p.callRate.toStringAsFixed(0)}/min',
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _gold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          // Chat row
          if (p.chatEnabled) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.chat_bubble_outline_rounded,
                      size: 20, color: _gold),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Chat Consultation',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1A1A2E),
                        )),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: p.isOnline ? _green : AppColors.textHint,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      p.isOnline ? 'Available' : 'Offline',
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Note: Chat / Call action buttons are in the sticky bottom bar
        ],
      );
}

// ── Why consult bullet list ───────────────────────────────────────────────────
class _WhyList extends StatelessWidget {
  final List<String> items;
  const _WhyList({required this.items});

  @override
  Widget build(BuildContext context) => Column(
        children: items
            .map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.check_circle_rounded,
                            size: 18, color: _gold),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(s,
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 13,
                              color: Color(0xFF3A3A3A),
                              height: 1.4,
                            )),
                      ),
                    ],
                  ),
                ))
            .toList(),
      );
}

// ── FAQ accordion ─────────────────────────────────────────────────────────────
class _FaqList extends StatefulWidget {
  final List<FaqItem> items;
  const _FaqList({required this.items});

  @override
  State<_FaqList> createState() => _FaqListState();
}

class _FaqListState extends State<_FaqList> {
  int _open = -1;

  @override
  Widget build(BuildContext context) => Column(
        children: widget.items.asMap().entries.map((e) {
          final i = e.key;
          final item = e.value;
          final isOpen = _open == i;
          return GestureDetector(
            onTap: () => setState(() => _open = isOpen ? -1 : i),
            child: Container(
              margin:
                  EdgeInsets.only(bottom: i < widget.items.length - 1 ? 10 : 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(item.q,
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A1A2E),
                              height: 1.3,
                            )),
                      ),
                      Icon(
                        isOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: const Color(0xFF999999),
                        size: 22,
                      ),
                    ],
                  ),
                  if (isOpen) ...[
                    const SizedBox(height: 8),
                    Text(item.a,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12.5,
                          color: Color(0xFF555555),
                          height: 1.5,
                        )),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      );
}

// ── Helpers ───────────────────────────────────────────────────────────────────
class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Text('•',
            style: TextStyle(fontSize: 11, color: Color(0xFF888888))),
      );
}

class _Photo extends StatelessWidget {
  final String? url;
  const _Photo({this.url});

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u != null && u.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: u,
        width: 100,
        height: 100,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        placeholder: (_, __) => _fallback(),
        errorWidget: (_, __, ___) => _fallback(),
      );
    }
    return Image.asset(
      AppConstants.astrologerAsset,
      width: 100,
      height: 100,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  Widget _fallback() => Container(
        color: AppColors.primaryLight,
        alignment: Alignment.center,
        child: const Icon(Icons.person_rounded,
            size: 44, color: AppColors.primary),
      );
}

// ── Sticky bottom bar: Chat + Call ───────────────────────────────────────────
/// Same look as the Chat screen's Start Chat / Start Call bar.
/// Tapping either button:
///   - Logged out  → /login
///   - Logged in   → /chat  (the Chat screen handles the start-call sheet)
class _StickyBar extends ConsumerWidget {
  final AstrologerProfile profile;
  const _StickyBar({required this.profile});

  static const _orange = Color(0xFFF57C00);

  /// Chat -> chat page with the Start Chat sheet; Call -> chat page with the
  /// Start Call sheet (same quick action History's "Call again" uses).
  /// Logged out -> login first.
  void _go(BuildContext context, WidgetRef ref, bool loggedIn, String action) {
    if (!loggedIn) {
      context.go('/login');
      return;
    }
    ref.read(chatQuickActionProvider.notifier).state = action;
    context.go('/chat');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(isAuthenticatedProvider);
    final astrologer = ref.watch(homeProvider).astrologer;
    final online = astrologer.isOnline;
    final p = profile;

    // Chat rate: show urgent rate when offline
    final chatRateStr = online
        ? '₹${p.chatRate.toStringAsFixed(0)}/min'
        : '₹${p.chatRate.toStringAsFixed(0)}/min';
    final callRateStr = '₹${p.callRate.toStringAsFixed(0)}/min';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      // Sits directly above the bottom nav bar (the nav bar owns the system inset)
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Online / offline status strip
          if (!online) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                      color: AppColors.danger, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Astro Bhushan Ji is offline · urgent rates apply',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          // Chat | Call buttons
          Row(
            children: [
              if (p.chatEnabled) ...[
                Expanded(child: _StickyBtn(
                  icon: Icons.chat_bubble_rounded,
                  label: 'Chat',
                  rate: chatRateStr,
                  color: _orange,
                  faded: !online,
                  onTap: () => _go(context, ref, loggedIn, 'chat'),
                )),
                if (p.callEnabled) const SizedBox(width: 10),
              ],
              if (p.callEnabled)
                Expanded(child: _StickyBtn(
                  icon: Icons.phone_in_talk_rounded,
                  label: 'Call',
                  rate: callRateStr,
                  color: AppColors.success,
                  faded: !online,
                  onTap: () => _go(context, ref, loggedIn, 'call'),
                )),
            ],
          ),
        ],
      ),
    );
  }
}

class _StickyBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final String rate;
  final Color color;
  final bool faded;
  final VoidCallback onTap;

  const _StickyBtn({
    required this.icon,
    required this.label,
    required this.rate,
    required this.color,
    required this.faded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = faded ? color.withOpacity(0.45) : color;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        )),
                    Text(rate,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10.5,
                          color: Colors.white.withOpacity(0.88),
                        )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
