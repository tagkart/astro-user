import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../api/wallet_api.dart';
import '../../core/app_colors.dart';
import '../../models/offer.dart';

/// Active coupons for the Home slider. The server already hides expired,
/// switched-off and used-up coupons; [Coupon.isValid] drops one that expires
/// while the app is open.
final homeOffersProvider =
    FutureProvider.autoDispose<List<Coupon>>((ref) async {
  try {
    return await WalletApi.instance.fetchCoupons();
  } catch (_) {
    return const <Coupon>[];
  }
});

String _inr(double v) {
  final whole = v == v.roundToDouble();
  final s = v.toStringAsFixed(whole ? 0 : 2);
  final parts = s.split('.');
  final digits = parts[0];
  // Indian grouping: 12,34,567
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final left = digits.length - i;
    b.write(digits[i]);
    if (left > 1 && (left == 4 || (left > 4 && (left - 3) % 2 == 0))) {
      b.write(',');
    }
  }
  return '\u20B9${b.toString()}${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// "Coupon offer" slider on the Home screen: one card per active coupon,
/// scrolling one after another. Tap opens Recharge with the coupon applied.
class HomeOfferBanner extends ConsumerStatefulWidget {
  const HomeOfferBanner({super.key});

  @override
  ConsumerState<HomeOfferBanner> createState() => _HomeOfferBannerState();
}

class _HomeOfferBannerState extends ConsumerState<HomeOfferBanner> {
  final _page = PageController(viewportFraction: 0.94);
  Timer? _timer;
  Timer? _resumeTimer;
  int _index = 0;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _next());
  }

  void _next() {
    if (!mounted || _touching || !_page.hasClients) return;
    final n = _count;
    if (n < 2) return;
    final to = (_index + 1) % n;
    _page.animateToPage(to,
        duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
  }

  int _count = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _resumeTimer?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(homeOffersProvider).valueOrNull ?? const <Coupon>[];
    final list = all.where((c) => c.isValid).toList();
    _count = list.length;
    if (list.isEmpty) return const SizedBox.shrink();
    if (_index >= list.length) _index = 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          SizedBox(
            // Compact: the card is as tall as its content (no empty gap inside);
            // grows a little with a bigger phone font size.
            height: 158 * MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3),
            child: Listener(
              onPointerDown: (_) => _touching = true,
              onPointerUp: (_) {
                // Resume auto-scroll a few seconds after the finger leaves
                _resumeTimer?.cancel();
                _resumeTimer = Timer(
                    const Duration(seconds: 4), () => _touching = false);
              },
              onPointerCancel: (_) => _touching = false,
              child: PageView.builder(
                controller: _page,
                itemCount: list.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _OfferCard(coupon: list[i]),
                ),
              ),
            ),
          ),
          if (list.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < list.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: i == _index ? 18 : 6,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? AppColors.primary
                          : AppColors.primary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  final Coupon coupon;
  const _OfferCard({required this.coupon});

  void _open(BuildContext context) {
    final amount = coupon.hasExample
        ? coupon.exAmount
        : (coupon.minRecharge > 0 ? coupon.minRecharge : 0);
    final q = 'coupon=${Uri.encodeQueryComponent(coupon.code)}'
        '${amount > 0 ? '&amount=${amount.round()}' : ''}';
    context.push('/settings/recharge?$q');
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final chips = <Widget>[
      if (coupon.hasExample && coupon.exExtra > 0)
        _chip('+${_inr(coupon.exExtra)} extra'),
      if (coupon.hasExample && coupon.exMinutes > 0)
        _chip('+${coupon.exMinutes} min chat / call'),
      if (coupon.minRecharge > 0)
        _chip('Min ${_inr(coupon.minRecharge)}', gold: false),
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(context),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [Color(0xFF8B0D1A), Color(0xFFBF1A2F), Color(0xFFD4572F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8B0D1A).withOpacity(0.25),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_offer_rounded,
                      color: Color(0xFFFFE08A), size: 14),
                  const SizedBox(width: 5),
                  const Text(
                    'COUPON OFFER',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: Color(0xFFFFE08A),
                    ),
                  ),
                  const Spacer(),
                  _CodeChip(code: coupon.code),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                coupon.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: white,
                ),
              ),
              const SizedBox(height: 2),
              if (coupon.hasExample)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'Pay ${_inr(coupon.exPay)}'),
                      const TextSpan(text: '  \u2192  '),
                      TextSpan(text: 'Get ${_inr(coupon.exCredit)}'),
                      const TextSpan(
                        text: '  in wallet',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ]),
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: white,
                    ),
                  ),
                )
              else
                Text(
                  coupon.benefit,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: white,
                  ),
                ),
              const SizedBox(height: 6),
              // One line only: on a narrow phone the chips shrink, never wrap
              // (a wrapped line would make the card taller than its box).
              if (chips.isNotEmpty)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < chips.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        chips[i],
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      coupon.validity,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10.5,
                        color: white.withOpacity(0.92),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Recharge now',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String text, {bool gold = true}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(
          color: gold ? const Color(0xFFFFE08A) : Colors.white24,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: gold ? const Color(0xFF5A3A00) : Colors.white,
          ),
        ),
      );
}

/// Code chip. Tap copies the code.
class _CodeChip extends StatelessWidget {
  final String code;
  const _CodeChip({required this.code});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Clipboard.setData(ClipboardData(text: code));
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('Code $code copied'),
            duration: const Duration(seconds: 2),
          ));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          code,
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
