import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import 'app_back.dart';
import '../screens/home_shell.dart';
import '../screens/home/home_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/signup_screen.dart';
import '../screens/auth/verify_otp_screen.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/appointment/appointment_screen.dart';
import '../screens/chat/chat_screen.dart';
import '../screens/history/history_screen.dart';
import '../screens/videos/videos_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/edit_profile_screen.dart';
import '../screens/settings/change_password_screen.dart';
import '../screens/settings/recharge_screen.dart';
import '../screens/settings/transactions_screen.dart';
import '../screens/call/call_screen.dart';
import '../screens/home/astrologer_profile_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authProvider);

  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) {
      final isAuthenticated = authState.isAuthenticated;
      final loc = state.matchedLocation;

      // Public routes — no redirect needed
      final publicRoutes = ['/login', '/signup', '/verify-otp', '/forgot-password'];
      final isPublic = publicRoutes.any((r) => loc.startsWith(r));

      // Protected routes that require login
      final protectedRoutes = ['/chat', '/history', '/settings'];
      final isProtected = protectedRoutes.any((r) => loc.startsWith(r));

      if (!isAuthenticated && isProtected) return '/login';
      if (isAuthenticated && loc == '/login') return '/home';
      return null;
    },
    routes: [
      // ── Home shell with bottom nav ──────────────────────────────────────
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, __) => const HomeScreen(),
          ),
          // Astrologer profile: inside the shell so the bottom nav bar stays
          // visible and the Chat / Call bar sits right above it.
          GoRoute(
            path: '/astrologer-profile',
            builder: (_, __) => const AstrologerProfileScreen(),
          ),
          GoRoute(
            path: '/appointment',
            builder: (_, __) => const AppointmentScreen(),
          ),
          GoRoute(
            path: '/chat',
            builder: (_, __) => const ChatScreen(),
          ),
          GoRoute(
            path: '/videos',
            builder: (_, __) => const VideosScreen(),
          ),
          GoRoute(
            path: '/history',
            builder: (_, __) => const HistoryScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (_, __) => const SettingsScreen(),
          ),
        ],
      ),

      // ── Auth routes (no bottom nav) ─────────────────────────────────────
      GoRoute(
        path: '/login',
        builder: (_, __) => const BackTo(target: '/home', child: LoginScreen()),
      ),
      GoRoute(
        path: '/signup',
        builder: (_, __) => const BackTo(target: '/login', child: SignupScreen()),
      ),
      GoRoute(
        path: '/verify-otp',
        builder: (_, state) {
          final email = state.extra as String? ?? '';
          return BackTo(target: '/signup', child: VerifyOtpScreen(email: email));
        },
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, __) => const BackTo(target: '/login', child: ForgotPasswordScreen()),
      ),

      // ── Settings sub-pages (no bottom nav) ─────────────────────────────
      GoRoute(
        path: '/settings/edit-profile',
        builder: (_, __) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/settings/change-password',
        builder: (_, __) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/settings/recharge',
        builder: (_, state) => RechargeScreen(
          // Opened from a coupon card on Home: apply that coupon automatically
          initialCoupon: state.uri.queryParameters['coupon'],
          initialAmount:
              double.tryParse(state.uri.queryParameters['amount'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/settings/transactions',
        builder: (_, __) => const TransactionsScreen(),
      ),
      // ── Call screen (full screen, no bottom nav) ────────────────────
      GoRoute(
        path: '/call',
        // UI only: the call itself runs in callProvider (started from Chat)
        builder: (_, __) => const CallScreen(),
      ),
    ],

    errorBuilder: (_, state) => Scaffold(
      body: Center(
        child: Text('Page not found: ${state.error}'),
      ),
    ),
  );
});
