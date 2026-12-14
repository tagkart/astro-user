import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Phone back button, app-wide:
///  - a screen with steps (e.g. Appointment) goes one step back first,
///  - any other tab goes back to Home,
///  - on Home the app closes.
/// Screens with steps register a handler; it returns true when it used the
/// back press.
typedef BackHandler = bool Function();

class AppBack {
  AppBack._();
  static final List<BackHandler> _handlers = [];

  static void add(BackHandler h) => _handlers.add(h);
  static void remove(BackHandler h) => _handlers.remove(h);

  /// Newest handler first. True = handled.
  static bool handle() {
    for (final h in _handlers.reversed.toList()) {
      if (h()) return true;
    }
    return false;
  }
}

/// For screens opened with context.go (login, sign up ...): there is nothing
/// under them to pop to, so the back button goes to [target] instead of
/// closing the app.
class BackTo extends StatelessWidget {
  final String target;
  final Widget child;
  const BackTo({super.key, required this.target, required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (nav.canPop()) {
          nav.pop();
        } else {
          context.go(target);
        }
      },
      child: child,
    );
  }
}