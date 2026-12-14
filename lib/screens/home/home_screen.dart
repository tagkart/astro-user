import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/astrologer.dart';
import '../../models/review.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import 'offer_banner.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeState = ref.watch(homeProvider);
    final astrologer = homeState.astrologer;
    final reviews =
        homeState.reviews.isEmpty ? Review.placeholders : homeState.reviews;
    final loggedIn = ref.watch(isAuthenticatedProvider);

    // Login / logout: reload, so the new-user offer shows only to users who
    // can still use it (the server hides it after the first call).
    ref.listen<bool>(isAuthenticatedProvider, (prev, next) {
      if (prev != next) {
        ref.read(homeProvider.notifier).fetch();
        ref.invalidate(homeOffersProvider);
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        displacement: 60,
        onRefresh: () async {
          ref.invalidate(homeOffersProvider);
          await ref.read(homeProvider.notifier).fetch();
        },
        child: CustomScrollView(
          slivers: [
            _HomeAppBar(astrologer: astrologer),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  // Same image slider as the website home page
                  if (astrologer.heroSlides.isNotEmpty) ...[
                    HeroSlider(images: astrologer.heroSlides),
                    const SizedBox(height: 10),
                    _NameUnderSlider(astrologer: astrologer),
                    const SizedBox(height: 12),
                  ],
                  _PromoBanner(astrologer: astrologer),
                  const SizedBox(height: 10),
                  // New user offer (admin-set minutes, hidden once used)
                  if (astrologer.hasFirstCallOffer) ...[
                    FirstCallOfferBanner(
                      label: astrologer.firstCallFreeLabel.isNotEmpty
                          ? astrologer.firstCallFreeLabel
                          : '${(astrologer.firstCallFreeSeconds / 60).round()} min',
                      astrologerName: astrologer.name,
                      loggedIn: loggedIn,
                      onTap: () => context.go(loggedIn ? '/chat' : '/signup'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  // Coupon / recharge offer (admin-set)
                  const HomeOfferBanner(),
                  _PersonalizedBanner(
                    astrologer: astrologer,
                    onTap: () => context.go('/appointment'),
                  ),
                  const SizedBox(height: 20),
                  _SectionHeader(title: 'Our Services'),
                  const SizedBox(height: 10),
                  const _ServicesRow(),
                  const SizedBox(height: 20),
                  _SectionHeader(title: 'Meet Your Astrologer'),
                  const SizedBox(height: 10),
                  _AstrologerCard(astrologer: astrologer),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'What Clients Say',
                    trailing: Row(children: [
                      const Icon(Icons.star_rounded,
                          color: Colors.amber, size: 14),
                      const SizedBox(width: 3),
                      Text('4.9/5',
                          style: AppTextStyles.bodySmall
                              .copyWith(fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary)),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  _ReviewsList(reviews: reviews),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppTextStyles.titleMedium),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// ── App Bar ───────────────────────────────────────────────────────────────────
class _HomeAppBar extends StatelessWidget {
  final AstrologerInfo astrologer;
  const _HomeAppBar({required this.astrologer});

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      backgroundColor: AppColors.primary,
      expandedHeight: 0,
      toolbarHeight: 56,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            astrologer.name.isNotEmpty ? astrologer.name : 'Astro Bhushan',
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(
            "India's Most Trusted Astrologer",
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 11,
              color: Colors.white.withOpacity(0.8),
            ),
          ),
        ],
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 14, top: 10, bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: astrologer.isOnline
                ? AppColors.success.withOpacity(0.18)
                : Colors.white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: astrologer.isOnline
                  ? AppColors.success.withOpacity(0.7)
                  : Colors.white.withOpacity(0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: astrologer.isOnline
                      ? const Color(0xFF4ADE80)
                      : Colors.white54,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                astrologer.isOnline ? 'Online' : 'Offline',
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Promo Banner ──────────────────────────────────────────────────────────────
class _PromoBanner extends StatelessWidget {
  final AstrologerInfo astrologer;
  const _PromoBanner({required this.astrologer});

  @override
  Widget build(BuildContext context) {
    if (astrologer.bannerImageUrl == null ||
        astrologer.bannerImageUrl!.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      height: 156,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: CachedNetworkImage(
          imageUrl: astrologer.bannerImageUrl!,
          width: double.infinity,
          height: 156,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            color: AppColors.shimmerBase,
            child: const Center(
              child: CircularProgressIndicator(
                  color: AppColors.primary, strokeWidth: 2),
            ),
          ),
          errorWidget: (_, __, ___) => _PersonalizedBannerFallback(
              title: astrologer.bannerTitle),
        ),
      ),
    );
  }
}

class _PersonalizedBannerFallback extends StatelessWidget {
  final String title;
  const _PersonalizedBannerFallback({required this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
      ),
      child: Center(
        child: Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            )),
      ),
    );
  }
}

// ── Personalized guidance banner ──────────────────────────────────────────────
class _PersonalizedBanner extends StatelessWidget {
  final AstrologerInfo astrologer;
  final VoidCallback onTap;
  const _PersonalizedBanner({required this.astrologer, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        height: 142,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: AppColors.primaryGradient,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withOpacity(0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Subtle decorative circles
            Positioned(
              right: -18,
              top: -18,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.06),
                ),
              ),
            ),
            Positioned(
              right: 20,
              bottom: -28,
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.05),
                ),
              ),
            ),
            // Admin DP
            Positioned(
              right: 14,
              top: 14,
              child: _AdminAvatar(
                imageUrl: astrologer.profileImageUrl,
                size: 50,
                isOnline: astrologer.isOnline,
              ),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 72, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '✨ ${astrologer.bannerTitle}',
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    astrologer.bannerSubtitle,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11,
                      color: Colors.white.withOpacity(0.82),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Book Now →',
                      style: TextStyle(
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
        ),
      ),
    );
  }
}

// ── Admin Avatar (public, reusable in Chat + Call screens) ────────────────────
class AdminAvatar extends StatelessWidget {
  final String? imageUrl;
  final double size;
  final bool isOnline;
  final bool showOnlineDot;

  /// Letter shown when no photo is set (e.g. 'A' for Astro Bhushan)
  final String? fallbackLabel;

  const AdminAvatar({
    super.key,
    this.imageUrl,
    this.size = 48,
    this.isOnline = false,
    this.showOnlineDot = true,
    this.fallbackLabel,
  });

  String get _fallback =>
      (fallbackLabel != null && fallbackLabel!.isNotEmpty)
          ? fallbackLabel!
          : '🧙';

  double get _fallbackFontSize => size * 0.42;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primaryLight,
            border: Border.all(
                color: AppColors.primary.withOpacity(0.25), width: 1.5),
          ),
          child: ClipOval(
            child: imageUrl != null && imageUrl!.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: imageUrl!,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => _fallbackWidget(),
                    errorWidget: (_, __, ___) => _fallbackWidget(),
                  )
                : _fallbackWidget(),
          ),
        ),
        if (showOnlineDot)
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              width: size * 0.22,
              height: size * 0.22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isOnline ? AppColors.online : AppColors.offline,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }

  Widget _fallbackWidget() {
    final isLetter = _fallback.length == 1 &&
        _fallback.toUpperCase() != _fallback.toLowerCase();
    return Container(
      // Letter → primary red fill with white letter;
      // emoji → primaryLight fill with emoji
      color: isLetter ? AppColors.primary : AppColors.primaryLight,
      alignment: Alignment.center,
      child: Text(
        _fallback,
        style: TextStyle(
          fontSize: _fallbackFontSize,
          fontWeight: FontWeight.w700,
          color: isLetter ? Colors.white : null,
        ),
      ),
    );
  }
}

// Private wrapper — no dot, used in banners
class _AdminAvatar extends StatelessWidget {
  final String? imageUrl;
  final double size;
  final bool isOnline;
  const _AdminAvatar(
      {this.imageUrl, required this.size, required this.isOnline});

  @override
  Widget build(BuildContext context) => AdminAvatar(
        imageUrl: imageUrl,
        size: size,
        isOnline: isOnline,
        showOnlineDot: false,
      );
}

// ── Services Row ──────────────────────────────────────────────────────────────
class _ServicesRow extends StatelessWidget {
  const _ServicesRow();

  static const _services = [
    {'icon': '🔮', 'name': 'Vedic\nAstrology'},
    {'icon': '🃏', 'name': 'Tarot\nReading'},
    {'icon': '🏠', 'name': 'Vastu\nConsult'},
    {'icon': '🔢', 'name': 'Numerology'},
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemCount: _services.length,
        itemBuilder: (_, i) {
          final s = _services[i];
          return Container(
            width: 80,
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(s['icon']!, style: const TextStyle(fontSize: 22)),
                const SizedBox(height: 5),
                Text(
                  s['name']!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ── Astrologer Card ───────────────────────────────────────────────────────────
class _AstrologerCard extends ConsumerWidget {
  final AstrologerInfo astrologer;
  const _AstrologerCard({required this.astrologer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          AdminAvatar(
            imageUrl: astrologer.profileImageUrl,
            size: 54,
            isOnline: astrologer.isOnline,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(astrologer.name,
                    style: AppTextStyles.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  astrologer.specialties.isNotEmpty
                      ? astrologer.specialties
                      : 'Vedic · Tarot · Vastu · Numerology',
                  style: AppTextStyles.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.star_rounded,
                        color: Colors.amber, size: 13),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        '${astrologer.rating} · ${_fmt(astrologer.totalConsultations)}+ consultations',
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          TextButton(
            onPressed: () => isAuthenticated
                ? context.go('/chat')
                : context.go('/login'),
            style: TextButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              textStyle: const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Consult'),
          ),
        ],
      ),
    );
  }

  String _fmt(int n) =>
      n >= 1000 ? '${(n / 1000).toStringAsFixed(0)}K' : n.toString();
}

// ── Reviews List ──────────────────────────────────────────────────────────────
/// "What Clients Say": cards keep scrolling sideways on their own (like the
/// website). Touch the list to hold it; it moves again after a moment.
class _ReviewsList extends StatefulWidget {
  final List<Review> reviews;
  const _ReviewsList({required this.reviews});

  @override
  State<_ReviewsList> createState() => _ReviewsListState();
}

class _ReviewsListState extends State<_ReviewsList> {
  final _ctrl = ScrollController();
  Timer? _tick;
  Timer? _resume;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (_held || !_ctrl.hasClients) return;
      _ctrl.jumpTo(_ctrl.offset + 1.4);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _resume?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _hold() {
    _resume?.cancel();
    _held = true;
  }

  void _release() {
    _resume?.cancel();
    _resume = Timer(const Duration(seconds: 2), () => _held = false);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.reviews;
    if (list.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 178,
      child: Listener(
        onPointerDown: (_) => _hold(),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: ListView.builder(
          controller: _ctrl,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          // No itemCount: the list repeats forever
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SizedBox(
              width: 275,
              child: _ReviewCard(review: list[i % list.length]),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final Review review;
  const _ReviewCard({required this.review});

  @override
  Widget build(BuildContext context) {
    final initial = review.userName.isNotEmpty
        ? review.userName[0].toUpperCase()
        : '?';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ...List.generate(
                    review.rating.round(),
                    (_) => const Icon(Icons.star_rounded,
                        color: Colors.amber, size: 14),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    review.rating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(review.text,
                  style: AppTextStyles.bodyMedium,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryLight,
                ),
                child: Center(
                  child: Text(
                    initial,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      review.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    // Review ID, just under the name (e.g. R20261457)
                    if (review.reviewCode != null &&
                        review.reviewCode!.isNotEmpty)
                      Text(
                        review.reviewCode!,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10,
                          letterSpacing: 0.4,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
// ── New user offer banner ─────────────────────────────────────────────────────
/// "🎁 NEW USER OFFER · Your First Call is 5 min FREE" — gold card with a
/// moving shine. Minutes come from the admin setting (server), and the server
/// hides the offer for users who already had a call.
class FirstCallOfferBanner extends StatefulWidget {
  final String label;           // e.g. "5 min"
  final String astrologerName;
  final bool loggedIn;
  final VoidCallback onTap;

  const FirstCallOfferBanner({
    super.key,
    required this.label,
    required this.astrologerName,
    required this.loggedIn,
    required this.onTap,
  });

  @override
  State<FirstCallOfferBanner> createState() => _FirstCallOfferBannerState();
}

class _FirstCallOfferBannerState extends State<FirstCallOfferBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  static const _gold = [Color(0xFFF59E0B), Color(0xFFFDE68A), Color(0xFFF59E0B)];

  @override
  Widget build(BuildContext context) {
    final name = widget.astrologerName.trim().isEmpty
        ? 'Astro Bhushan'
        : widget.astrologerName.trim();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          // Gold gradient border
          padding: const EdgeInsets.all(1.8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: _gold),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFF59E0B).withOpacity(0.25),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14.2),
            child: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFFFFAF0), Colors.white],
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFFEF3C7),
                        ),
                        alignment: Alignment.center,
                        child: const Text('🎁', style: TextStyle(fontSize: 24)),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'NEW USER OFFER',
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: Color(0xFFD97706),
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text.rich(
                              TextSpan(
                                text: 'Your First Call is ',
                                children: [
                                  TextSpan(
                                    text: '${widget.label} FREE',
                                    style: const TextStyle(color: AppColors.primary),
                                  ),
                                ],
                              ),
                              maxLines: 2,
                              style: const TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Talk to $name ji. After that, pay only per second.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption
                                  .copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.loggedIn
                                  ? Icons.phone_in_talk_rounded
                                  : Icons.person_add_alt_1_rounded,
                              size: 15,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              widget.loggedIn ? 'Call' : 'Join',
                              style: const TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Moving shine
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _shine,
                      builder: (_, __) {
                        final t = Curves.easeInOut.transform(
                            (_shine.value * 1.6).clamp(0.0, 1.0));
                        return FractionalTranslation(
                          translation: Offset(-1.2 + t * 2.6, 0),
                          child: Transform(
                            transform: Matrix4.skewX(-0.35),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: 0.35,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [
                                    Colors.white.withOpacity(0),
                                    Colors.white.withOpacity(0.55),
                                    Colors.white.withOpacity(0),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Website image slider ─────────────────────────────────────────────────────
/// The same slides as the website home page (16:9 images, never cropped).
/// Size follows the phone: small (< 360 dp) and medium phones use the full
/// width, large phones / tablets get a wider, centred slider with a max width.
class HeroSlider extends StatefulWidget {
  final List<String> images;
  const HeroSlider({super.key, required this.images});

  @override
  State<HeroSlider> createState() => _HeroSliderState();
}

class _HeroSliderState extends State<HeroSlider> {
  final _page = PageController();
  Timer? _auto;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _startAuto();
  }

  void _startAuto() {
    _auto?.cancel();
    if (widget.images.length < 2) return;
    // Same speed as the website slider (3.5 s)
    _auto = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!mounted || !_page.hasClients) return;
      final next = (_index + 1) % widget.images.length;
      _page.animateToPage(next,
          duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      // small / medium / large
      final double side = w < 360 ? 12 : (w < 600 ? 16 : 24);
      final double maxW = w < 600 ? double.infinity : 720;
      final double radius = w < 360 ? 14 : (w < 600 ? 18 : 24);
      final double dot = w < 360 ? 6 : 7;

      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.10),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Listener(
                        // finger on the slider: pause; let go: continue
                        onPointerDown: (_) => _auto?.cancel(),
                        onPointerUp: (_) => _startAuto(),
                        onPointerCancel: (_) => _startAuto(),
                        child: PageView.builder(
                          controller: _page,
                          itemCount: widget.images.length,
                          onPageChanged: (i) => setState(() => _index = i),
                          itemBuilder: (_, i) => CachedNetworkImage(
                            imageUrl: widget.images[i],
                            fit: BoxFit.cover,
                            placeholder: (_, __) =>
                                Container(color: AppColors.shimmerBase),
                            errorWidget: (_, __, ___) =>
                                Container(color: AppColors.primaryLight),
                          ),
                        ),
                      ),
                      if (widget.images.length > 1)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 8,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < widget.images.length; i++)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 250),
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  width: i == _index ? dot * 2.4 : dot,
                                  height: dot,
                                  decoration: BoxDecoration(
                                    color: i == _index
                                        ? Colors.white
                                        : Colors.white.withOpacity(0.55),
                                    borderRadius: BorderRadius.circular(dot),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// "Astro Bhushan Ji" + "15+ Years Experience" under the slider.
class _NameUnderSlider extends StatelessWidget {
  final AstrologerInfo astrologer;
  const _NameUnderSlider({required this.astrologer});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final double nameSize = w < 360 ? 16 : (w < 600 ? 18 : 22);
    final double subSize = w < 360 ? 11.5 : (w < 600 ? 12.5 : 14);
    final name = astrologer.name.trim().isEmpty ? 'Astro Bhushan' : astrologer.name.trim();
    final exp = astrologer.experienceYears;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Text(
            name.toLowerCase().endsWith('ji') ? name : '$name Ji',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: nameSize,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (exp > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.workspace_premium_rounded,
                          size: subSize + 3, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        '$exp+ Years Experience',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: subSize,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              if (astrologer.title.trim().isNotEmpty)
                Text(
                  astrologer.title.trim(),
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: subSize,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
